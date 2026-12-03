//
//  LiveTranscriber.swift
//  Qullaq
//
//  capture (mic = me, system audio = them) → SpeechChunker → one serial
//  Whisper queue → time-ordered TranscriptSegments.
//

import Combine
import CoreAudio
import Foundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "LiveTranscriber")

@MainActor
final class LiveTranscriber: ObservableObject {
    /// Sorted by start time.
    @Published private(set) var segments: [TranscriptSegment] = []
    @Published private(set) var levels: [TranscriptSource: Float] = [.me: 0, .them: 0]
    /// Chunks cut but not yet transcribed (backlog when Whisper is slower than speech).
    @Published private(set) var pendingChunks = 0

    let startedAt: Date
    /// Host clock at `startedAt`; capture buffers are placed on the session timeline against it.
    private let startHostTime: UInt64

    private let engine: WhisperEngine
    private let mode: CaptureMode
    private let language: String?
    private let vocabularyPrompt: String?
    private let echoCancellation: Bool

    private var captures: [TranscriptSource: AudioSourceCapture] = [:]
    private let chunking = ChunkingState()
    private var continuation: AsyncStream<AudioChunk>.Continuation?
    private var consumerTask: Task<Void, Never>?
    private var isStarted = false
    private var isFinished = false

    init(engine: WhisperEngine, mode: CaptureMode, language: String?, vocabularyPrompt: String?, echoCancellation: Bool) {
        self.engine = engine
        self.mode = mode
        self.language = language
        self.vocabularyPrompt = vocabularyPrompt
        self.echoCancellation = echoCancellation
        self.startedAt = Date()
        self.startHostTime = AudioGetCurrentHostTime()
    }

    /// Starts the microphone, plus system audio in `.meeting` mode.
    func start() throws {
        guard !isStarted, !isFinished else { return }

        let (stream, continuation) = AsyncStream<AudioChunk>.makeStream(bufferingPolicy: .unbounded)
        self.continuation = continuation
        startConsumer(stream)

        var started: [AudioSourceCapture] = []
        do {
            let mic = MicrophoneCapture(echoCancellation: echoCancellation)
            wire(mic, as: .me)
            try mic.start()
            started.append(mic)
            captures[.me] = mic

            if mode == .meeting {
                let system = SystemAudioCapture()
                wire(system, as: .them)
                try system.start()
                started.append(system)
                captures[.them] = system
            }
        } catch {
            started.forEach { $0.stop() }
            captures.removeAll()
            continuation.finish()
            consumerTask?.cancel()
            consumerTask = nil
            self.continuation = nil
            throw error
        }

        isStarted = true
        logger.info("Live transcription started (\(self.mode.rawValue, privacy: .public))")
    }

    /// Stops capture, transcribes what is still buffered and returns the full transcript.
    func finish() async -> [TranscriptSegment] {
        guard isStarted, !isFinished else { return segments }
        isFinished = true

        captures.values.forEach { $0.stop() }
        captures.removeAll()

        let continuation = self.continuation
        let chunking = self.chunking
        let flushed: Int = await withCheckedContinuation { (done: CheckedContinuation<Int, Never>) in
            chunking.queue.async {
                chunking.isClosed = true
                let chunks = chunking.flushAll()
                for chunk in chunks {
                    continuation?.yield(chunk)
                }
                continuation?.finish()
                done.resume(returning: chunks.count)
            }
        }
        pendingChunks += flushed

        await consumerTask?.value
        consumerTask = nil
        self.continuation = nil
        levels = [.me: 0, .them: 0]
        logger.info("Live transcription finished: \(self.segments.count) segments")
        return segments
    }

    /// Stops everything and drops the backlog.
    func cancel() {
        isFinished = true
        captures.values.forEach { $0.stop() }
        captures.removeAll()
        let chunking = self.chunking
        chunking.queue.async { chunking.isClosed = true }
        continuation?.finish()
        continuation = nil
        consumerTask?.cancel()
        consumerTask = nil
        pendingChunks = 0
        levels = [.me: 0, .them: 0]
    }

    // MARK: - Private

    private func wire(_ capture: AudioSourceCapture, as source: TranscriptSource) {
        let chunking = self.chunking
        let continuation = self.continuation
        let startHostTime = self.startHostTime

        capture.onSamples = { [weak self] samples, hostTime in
            let time = hostTime.map { SessionClock.seconds(hostTime: $0, since: startHostTime) }
            chunking.queue.async {
                guard !chunking.isClosed else { return }
                let chunks = chunking.append(samples, at: time, from: source)
                guard !chunks.isEmpty else { return }
                for chunk in chunks {
                    continuation?.yield(chunk)
                }
                let count = chunks.count
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.pendingChunks += count }
                }
            }
        }

        capture.onLevel = { [weak self] level in
            chunking.queue.async {
                guard let value = chunking.throttledLevel(level, from: source) else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, !self.isFinished else { return }
                        self.levels[source] = value
                    }
                }
            }
        }
    }

    private func startConsumer(_ stream: AsyncStream<AudioChunk>) {
        let engine = self.engine
        let language = self.language
        let prompt = self.vocabularyPrompt
        consumerTask = Task { [weak self] in
            for await chunk in stream {
                if Task.isCancelled { break }
                let pieces: [WhisperPiece]
                do {
                    pieces = try await engine.transcribe(chunk.samples, language: language, prompt: prompt)
                } catch {
                    logger.error("Whisper failed on a \(chunk.duration, format: .fixed(precision: 1))s chunk: \(error.localizedDescription, privacy: .public)")
                    pieces = []
                }
                self?.ingest(chunk, pieces)
            }
        }
    }

    private func ingest(_ chunk: AudioChunk, _ pieces: [WhisperPiece]) {
        pendingChunks = max(0, pendingChunks - 1)
        guard !pieces.isEmpty else { return }
        let new = pieces.map { piece in
            TranscriptSegment(
                source: chunk.source,
                start: chunk.start + piece.start,
                end: chunk.start + max(piece.end, piece.start),
                text: piece.text
            )
        }
        var merged = segments
        merged.append(contentsOf: new)
        merged.sort { $0.start < $1.start }
        segments = merged
    }
}

/// Chunkers and meter throttling, touched only on `queue`.
private final class ChunkingState: @unchecked Sendable {
    let queue = DispatchQueue(label: "com.qullaq.transcriber.chunking", qos: .userInitiated)
    var isClosed = false

    private var chunkers: [TranscriptSource: SpeechChunker] = [
        .me: SpeechChunker(source: .me),
        .them: SpeechChunker(source: .them),
    ]
    private var lastLevelPublish: [TranscriptSource: CFAbsoluteTime] = [:]
    private var peakLevel: [TranscriptSource: Float] = [:]

    func append(_ samples: [Float], at time: TimeInterval?, from source: TranscriptSource) -> [AudioChunk] {
        chunkers[source, default: SpeechChunker(source: source)].append(samples, at: time)
    }

    func flushAll() -> [AudioChunk] {
        var chunks: [AudioChunk] = []
        for source in TranscriptSource.allCases {
            if let chunk = chunkers[source]?.flush() {
                chunks.append(chunk)
            }
        }
        return chunks
    }

    /// Peak level over ~60 ms windows, so meters update ~16×/s per source.
    func throttledLevel(_ level: Float, from source: TranscriptSource) -> Float? {
        let peak = max(peakLevel[source] ?? 0, level)
        let now = CFAbsoluteTimeGetCurrent()
        if now - (lastLevelPublish[source] ?? 0) >= 0.06 {
            lastLevelPublish[source] = now
            peakLevel[source] = 0
            return peak
        }
        peakLevel[source] = peak
        return nil
    }
}

/// Converts capture host times to seconds on the session timeline.
enum SessionClock {
    static func seconds(hostTime: UInt64, since start: UInt64) -> TimeInterval {
        guard hostTime > start else { return 0 }
        return Double(AudioConvertHostTimeToNanos(hostTime - start)) / 1_000_000_000
    }
}
