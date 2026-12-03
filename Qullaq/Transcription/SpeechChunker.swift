//
//  SpeechChunker.swift
//  Qullaq
//
//  Energy-based voice activity chunking. Cuts each source's stream into
//  utterance-sized pieces (≤28 s, Whisper's window is 30 s) at pauses, and
//  never sends pure silence to Whisper.
//

import Foundation

struct AudioChunk: Sendable {
    var source: TranscriptSource
    /// Seconds since the session started (this source's sample clock).
    var start: TimeInterval
    var samples: [Float]

    var duration: TimeInterval { Double(samples.count) / 16_000 }
}

struct SpeechChunker {
    let source: TranscriptSource
    let sampleRate: Int
    let threshold: Float

    /// 10 ms analysis frames.
    let frameSize: Int
    let minVoicedToCut: Int
    let silenceToCut: Int
    let maxChunk: Int
    let minVoicedToEmit: Int
    /// Silence kept in front of speech so word onsets are not clipped.
    let leadingPad: Int

    /// Samples received so far; the clock for chunk start times.
    private(set) var totalSamples = 0
    private var pending: [Float] = []
    private var pendingStart = 0
    private var voicedSamples = 0
    private var trailingSilence = 0
    /// Partial frame carried to the next append.
    private var remainder: [Float] = []

    init(source: TranscriptSource, sampleRate: Int = 16_000, threshold: Float = 0.008) {
        self.source = source
        self.sampleRate = sampleRate
        self.threshold = threshold
        frameSize = sampleRate / 100
        minVoicedToCut = sampleRate * 2
        silenceToCut = Int(Double(sampleRate) * 0.7)
        maxChunk = sampleRate * 28
        minVoicedToEmit = sampleRate / 2
        leadingPad = Int(Double(sampleRate) * 0.3)
    }

    mutating func append(_ samples: [Float]) -> [AudioChunk] {
        var chunks: [AudioChunk] = []
        var input = remainder
        input.append(contentsOf: samples)
        remainder.removeAll(keepingCapacity: true)

        var index = 0
        while index + frameSize <= input.count {
            let frame = input[index..<(index + frameSize)]
            index += frameSize
            if let chunk = process(frame) {
                chunks.append(chunk)
            }
        }
        if index < input.count {
            remainder = Array(input[index...])
        }
        return chunks
    }

    /// Emits whatever speech is still pending (end of session).
    mutating func flush() -> AudioChunk? {
        if !remainder.isEmpty {
            pending.append(contentsOf: remainder)
            totalSamples += remainder.count
            remainder.removeAll()
        }
        return cut(force: true)
    }

    // MARK: - Private

    private mutating func process(_ frame: ArraySlice<Float>) -> AudioChunk? {
        var sum: Float = 0
        for sample in frame { sum += sample * sample }
        let rms = (sum / Float(frame.count)).squareRoot()
        let voiced = rms > threshold

        pending.append(contentsOf: frame)
        totalSamples += frame.count

        if voiced {
            voicedSamples += frame.count
            trailingSilence = 0
        } else {
            trailingSilence += frame.count
        }

        // No speech yet: keep only a short pad of silence.
        if voicedSamples == 0, pending.count > leadingPad {
            let drop = pending.count - leadingPad
            pending.removeFirst(drop)
            pendingStart += drop
            return nil
        }

        if voicedSamples >= minVoicedToCut, trailingSilence >= silenceToCut {
            return cut(force: false)
        }
        if pending.count >= maxChunk {
            return cut(force: true)
        }
        return nil
    }

    private mutating func cut(force: Bool) -> AudioChunk? {
        defer {
            pendingStart += pending.count
            pending.removeAll(keepingCapacity: true)
            voicedSamples = 0
            trailingSilence = 0
        }
        guard voicedSamples >= minVoicedToEmit else { return nil }

        // Trim most of the trailing silence, keeping a short tail.
        var samples = pending
        let keepTail = leadingPad
        if trailingSilence > keepTail {
            samples.removeLast(min(samples.count, trailingSilence - keepTail))
        }
        return AudioChunk(
            source: source,
            start: Double(pendingStart) / Double(sampleRate),
            samples: samples
        )
    }
}
