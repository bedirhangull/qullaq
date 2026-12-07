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
    /// Everything Whisper produced, sorted by start time (the raw transcript).
    @Published private(set) var segments: [TranscriptSegment] = []
    /// `segments` without the microphone's echo of the other side, for the live view.
    @Published private(set) var visibleSegments: [TranscriptSegment] = []
    @Published private(set) var levels: [TranscriptSource: Float] = [.me: 0, .them: 0]
    /// Chunks cut but not yet transcribed (backlog when Whisper is slower than speech).
    @Published private(set) var pendingChunks = 0
    /// Whether echo cancellation is wanted for the current output route.
    @Published private(set) var echoCancellation = false

    let startedAt: Date
    /// Host clock at `startedAt`; capture buffers are placed on the session timeline against it.
    private let startHostTime: UInt64

    private let engine: WhisperEngine
    private let mode: CaptureMode
    private let language: String?
    private let vocabularyPrompt: String?
    private let echoMode: EchoCancellationMode

    private var captures: [TranscriptSource: AudioSourceCapture] = [:]
    private let chunking = ChunkingState()
    #if DEBUG
    /// Test recordings log each source's 2 s peak level (-1 = no audio callbacks at all).
    var logsLevels = false {
        didSet { chunking.logsLevels = logsLevels }
    }
    #endif
    private var continuation: AsyncStream<AudioChunk>.Continuation?
    private var consumerTask: Task<Void, Never>?
    private var isStarted = false
    private var isFinished = false

    init(engine: WhisperEngine, mode: CaptureMode, language: String?, vocabularyPrompt: String?, echoMode: EchoCancellationMode) {
        self.engine = engine
        self.mode = mode
        self.language = language
        self.vocabularyPrompt = vocabularyPrompt
        self.echoMode = echoMode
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
            // Fixed for the whole recording: nothing switches it on or off mid-way any more.
            echoCancellation = Self.wantsEchoCancellation(mode: echoMode, capture: mode)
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
                for var chunk in chunks {
                    chunk.cutAt = CFAbsoluteTimeGetCurrent()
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

    /// Apple voice processing on the microphone. Never in `.meeting` mode: with it on, the Core
    /// Audio process tap delivers no audio at all (measured 2026-12-03: system audio silent with
    /// "Açık" and "Otomatik" on speakers, fine with it off), so a meeting would lose the other
    /// side. There the echo is removed in software instead (`TranscriptMerger.droppingEcho`).
    /// A room recording uses it only when the user turns it on.
    nonisolated static func wantsEchoCancellation(mode: EchoCancellationMode, capture: CaptureMode) -> Bool {
        capture == .room && mode == .on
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
                for var chunk in chunks {
                    chunk.cutAt = CFAbsoluteTimeGetCurrent()
                    continuation?.yield(chunk)
                }
                let count = chunks.count
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { self?.pendingChunks += count }
                }
            }
        }

        capture.onLevel = { [weak self] rms in
            let level = AudioLevel.normalized(rms: rms)
            chunking.queue.async {
                #if DEBUG
                chunking.trackLevel(rms: rms, from: source)
                #endif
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
                let whisperStart = CFAbsoluteTimeGetCurrent()
                do {
                    pieces = try await engine.transcribe(chunk.samples, language: language, prompt: prompt)
                    let done = CFAbsoluteTimeGetCurrent()
                    let waiting = await MainActor.run { self?.pendingChunks ?? 0 }
                    // Live latency, per chunk: speech end → cut, queue wait, Whisper, cut → text.
                    logger.info("Chunk latency: src=\(chunk.source.rawValue, privacy: .public) dur=\(chunk.duration, format: .fixed(precision: 2))s cut=\(chunk.cutReason.rawValue, privacy: .public) speechEnd→cut=\(chunk.speechEndToCut, format: .fixed(precision: 2))s queue=\(whisperStart - chunk.cutAt, format: .fixed(precision: 2))s whisper=\(done - whisperStart, format: .fixed(precision: 2))s cut→text=\(done - chunk.cutAt, format: .fixed(precision: 2))s speechEnd→text=\(chunk.speechEndToCut + done - chunk.cutAt, format: .fixed(precision: 2))s pending=\(waiting)")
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
        let merged = TranscriptMerger.ordered(segments + new)
        segments = merged
        visibleSegments = mode == .meeting ? TranscriptMerger.droppingEcho(merged) : merged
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

    #if DEBUG
    var logsLevels = false
    private var levelPeak: [TranscriptSource: Float] = [:]
    private var levelFloor: [TranscriptSource: Float] = [:]
    private var levelCallbacks: [TranscriptSource: Int] = [:]
    private var levelLogged = CFAbsoluteTimeGetCurrent()

    /// Test recordings: every 2 s, each source's meter peak (0...1) plus its raw RMS peak and
    /// floor in dBFS (-1 / "none" = no audio callbacks at all).
    func trackLevel(rms: Float, from source: TranscriptSource) {
        guard logsLevels else { return }
        levelPeak[source] = max(levelPeak[source] ?? 0, rms)
        levelFloor[source] = min(levelFloor[source] ?? .greatestFiniteMagnitude, rms)
        levelCallbacks[source, default: 0] += 1
        let now = CFAbsoluteTimeGetCurrent()
        guard now - levelLogged >= 2 else { return }
        levelLogged = now
        logger.info("Test levels (2 s peak): me=\(self.levelText(.me), privacy: .public) them=\(self.levelText(.them), privacy: .public)")
        levelPeak = [:]
        levelFloor = [:]
        levelCallbacks = [:]
    }

    private func levelText(_ source: TranscriptSource) -> String {
        guard let peak = levelPeak[source], let floor = levelFloor[source] else { return "-1 (none)" }
        // Callbacks per second: how often this source's meter can change at all.
        let rate = Double(levelCallbacks[source] ?? 0) / 2
        return String(format: "%.4f (peak %.1f / floor %.1f dBFS, %.0f Hz)", AudioLevel.normalized(rms: peak), AudioLevel.dBFS(peak), AudioLevel.dBFS(floor), rate)
    }
    #endif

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
