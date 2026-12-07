//
//  SpeechChunker.swift
//  Qullaq
//
//  Energy-based voice activity chunking. Cuts each source's stream into
//  utterance-sized pieces at pauses, and never sends pure silence to Whisper.
//
//  Live latency is chunk length + pause + Whisper time, so pieces stay short: a 0.5 s pause
//  ends an utterance; after 5 s a 0.2 s breath is enough; at 8 s the piece is split at the
//  quietest 10 ms frame of its last second (between words, not mid-word). Before 2026-12-07
//  continuous speech grew to 28 s pieces and its first words reached the screen ~18 s late.
//

import Foundation

struct AudioChunk: Sendable {
    enum CutReason: String, Sendable {
        /// The speaker paused.
        case pause
        /// The length limit split continuous speech.
        case length
        /// The recording ended (flush).
        case end
        /// The capture clock jumped (device restart, late start).
        case gap
    }

    var source: TranscriptSource
    /// Seconds since the session started (this source's sample clock).
    var start: TimeInterval
    var samples: [Float]
    /// Latency measurement: how long after the last voiced frame the chunk was cut (0 when the
    /// length limit cut it mid-speech), why it was cut, and when it was handed to Whisper.
    var speechEndToCut: TimeInterval = 0
    var cutReason: CutReason = .pause
    var cutAt: CFAbsoluteTime = 0

    /// Only the length limit counts; the forced cut at the end of a recording used to be
    /// reported as "by length" too.
    var cutByLength: Bool { cutReason == .length }
    var duration: TimeInterval { Double(samples.count) / 16_000 }
}

/// Pause and length limits, in seconds.
struct ChunkTiming: Sendable, Equatable {
    /// Voiced audio needed before a pause may end the chunk.
    var minVoicedToCut: Double = 1.5
    /// A pause this long ends an utterance. Each 0.1 s here is 0.1 s of latency after every
    /// sentence; below ~0.4 s Turkish speakers' mid-sentence pauses start to split clauses.
    var silenceToCut: Double = 0.5
    /// Past this length a short breath is enough to cut.
    var softMax: Double = 5
    var softSilence: Double = 0.2
    /// Hard limit: continuous speech is split here, at the quietest frame of the last `splitSearch`.
    var hardMax: Double = 8
    var splitSearch: Double = 1

    static let live = ChunkTiming()
}

struct SpeechChunker {
    let source: TranscriptSource
    let sampleRate: Int
    let threshold: Float

    /// 10 ms analysis frames.
    let frameSize: Int
    let minVoicedToCut: Int
    let silenceToCut: Int
    let softMax: Int
    let softSilence: Int
    let maxChunk: Int
    let splitSearchFrames: Int
    let minVoicedToEmit: Int
    /// Silence kept in front of speech so word onsets are not clipped.
    let leadingPad: Int
    /// A capture timestamp this far ahead of the sample clock counts as a gap (device restart,
    /// late start); smaller differences are jitter and ignored.
    let gapTolerance: Int

    /// Samples received so far; the clock for chunk start times.
    private(set) var totalSamples = 0
    private var pending: [Float] = []
    /// RMS of each 10 ms frame in `pending`, to find a quiet place for a length split.
    private var energies: [Float] = []
    private var pendingStart = 0
    private var voicedSamples = 0
    private var trailingSilence = 0
    /// Partial frame carried to the next append.
    private var remainder: [Float] = []

    init(source: TranscriptSource, sampleRate: Int = 16_000, threshold: Float = 0.008, timing: ChunkTiming = .live) {
        self.source = source
        self.sampleRate = sampleRate
        self.threshold = threshold
        frameSize = sampleRate / 100
        let rate = Double(sampleRate)
        minVoicedToCut = Int(rate * timing.minVoicedToCut)
        silenceToCut = Int(rate * timing.silenceToCut)
        softMax = Int(rate * timing.softMax)
        softSilence = Int(rate * timing.softSilence)
        maxChunk = Int(rate * timing.hardMax)
        splitSearchFrames = max(1, Int(timing.splitSearch * 100))
        minVoicedToEmit = sampleRate / 2
        leadingPad = Int(Double(sampleRate) * 0.3)
        gapTolerance = sampleRate / 4
    }

    /// Appends samples whose first sample was captured `time` seconds after the session started.
    /// If audio went missing (the device restarted, the source started late) the clock jumps
    /// ahead so this source's chunk times stay comparable with the other source's.
    mutating func append(_ samples: [Float], at time: TimeInterval?) -> [AudioChunk] {
        var chunks: [AudioChunk] = []
        if let time, time.isFinite {
            let position = Int((time * Double(sampleRate)).rounded())
            let gap = position - (totalSamples + remainder.count)
            if gap > gapTolerance, let chunk = skip(gap) {
                chunks.append(chunk)
            }
        }
        chunks += append(samples)
        return chunks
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
        return cut(reason: .end)
    }

    // MARK: - Private

    /// Closes the pending utterance (audio on both sides of a gap is not one utterance) and
    /// advances the clock by `gap` samples without feeding silence through the VAD.
    private mutating func skip(_ gap: Int) -> AudioChunk? {
        if !remainder.isEmpty {
            pending.append(contentsOf: remainder)
            totalSamples += remainder.count
            remainder.removeAll()
        }
        let chunk = cut(reason: .gap)
        totalSamples += gap
        pendingStart += gap
        return chunk
    }

    private mutating func process(_ frame: ArraySlice<Float>) -> AudioChunk? {
        var sum: Float = 0
        for sample in frame { sum += sample * sample }
        let rms = (sum / Float(frame.count)).squareRoot()
        let voiced = rms > threshold

        pending.append(contentsOf: frame)
        energies.append(rms)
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
            energies.removeFirst(min(energies.count, drop / frameSize))
            pendingStart += drop
            return nil
        }

        if voicedSamples >= minVoicedToCut {
            if trailingSilence >= silenceToCut { return cut(reason: .pause) }
            if pending.count >= softMax, trailingSilence >= softSilence { return cut(reason: .pause) }
        }
        if pending.count >= maxChunk {
            return split()
        }
        return nil
    }

    /// Continuous speech hit the length limit: cut after the quietest frame of the last
    /// `splitSearchFrames` (the latest one on a tie, so a steady signal is cut at the limit) and
    /// keep the rest as the start of the next chunk.
    private mutating func split() -> AudioChunk? {
        let frames = energies.count
        guard frames * frameSize == pending.count, frames > 1 else { return cut(reason: .length) }
        var quietest = frames - 1
        for index in stride(from: frames - 1, through: max(0, frames - splitSearchFrames), by: -1)
        where energies[index] < energies[quietest] {
            quietest = index
        }
        let boundary = (quietest + 1) * frameSize
        guard boundary < pending.count else { return cut(reason: .length) }

        let headVoiced = energies[...quietest].filter { $0 > threshold }.count * frameSize
        let chunk = headVoiced >= minVoicedToEmit
            ? AudioChunk(
                source: source,
                start: Double(pendingStart) / Double(sampleRate),
                samples: Array(pending[..<boundary]),
                speechEndToCut: 0,
                cutReason: .length
            )
            : nil

        pending.removeFirst(boundary)
        energies.removeFirst(quietest + 1)
        pendingStart += boundary
        voicedSamples = energies.filter { $0 > threshold }.count * frameSize
        trailingSilence = (energies.reversed().firstIndex(where: { $0 > threshold }) ?? energies.count) * frameSize
        return chunk
    }

    private mutating func cut(reason: AudioChunk.CutReason) -> AudioChunk? {
        defer {
            pendingStart += pending.count
            pending.removeAll(keepingCapacity: true)
            energies.removeAll(keepingCapacity: true)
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
            samples: samples,
            speechEndToCut: reason == .length ? 0 : Double(trailingSilence) / Double(sampleRate),
            cutReason: reason
        )
    }
}
