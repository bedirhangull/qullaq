//
//  SpeechChunkerTests.swift
//  QullaqTests
//

import CoreAudio
import XCTest
@testable import Qullaq

final class SpeechChunkerTests: XCTestCase {
    private let rate = 16_000

    private func silence(_ seconds: Double) -> [Float] {
        [Float](repeating: 0, count: Int(seconds * Double(rate)))
    }

    /// A 220 Hz tone at 0.1 amplitude (RMS ≈ 0.07, well above the threshold).
    private func speech(_ seconds: Double) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { 0.1 * sin(2 * .pi * 220 * Float($0) / Float(rate)) }
    }

    func testPureSilenceNeverEmits() {
        var chunker = SpeechChunker(source: .me)
        XCTAssertTrue(chunker.append(silence(40)).isEmpty)
        XCTAssertNil(chunker.flush())
    }

    func testCutsAfterPauseFollowingEnoughSpeech() {
        var chunker = SpeechChunker(source: .them)
        var chunks = chunker.append(silence(1))
        chunks += chunker.append(speech(3))
        XCTAssertTrue(chunks.isEmpty, "no pause yet")
        chunks += chunker.append(silence(1))
        XCTAssertEqual(chunks.count, 1)
        let chunk = chunks[0]
        XCTAssertEqual(chunk.source, .them)
        // Leading silence dropped except a ~0.3 s pad.
        XCTAssertEqual(chunk.start, 0.7, accuracy: 0.02)
        // 0.3 s pad + 3 s speech + 0.3 s tail.
        XCTAssertEqual(chunk.duration, 3.6, accuracy: 0.05)
    }

    func testChunksCarryTheirCutLatency() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(speech(3))
        chunks += chunker.append(silence(1))
        XCTAssertEqual(chunks.count, 1)
        XCTAssertFalse(chunks[0].cutByLength)
        XCTAssertEqual(chunks[0].speechEndToCut, 0.5, accuracy: 0.02, "cut after the pause threshold")
        XCTAssertEqual(chunks[0].cutReason, .pause)

        var long = SpeechChunker(source: .me)
        let byLength = long.append(speech(30))
        XCTAssertEqual(byLength.count, 3)
        XCTAssertTrue(byLength[0].cutByLength, "cut mid-speech by the length limit")
        XCTAssertEqual(byLength[0].speechEndToCut, 0, accuracy: 0.001)
    }

    func testShortPauseDoesNotCut() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(speech(2.5))
        chunks += chunker.append(silence(0.3))
        chunks += chunker.append(speech(1))
        XCTAssertTrue(chunks.isEmpty)
    }

    func testLongSpeechIsCutAtMaximum() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(speech(60))
        // The tone's frame RMS ripples with phase, so each split lands in the last second before 8 s.
        XCTAssertEqual(chunks.count, 7)
        for chunk in chunks {
            XCTAssertEqual(chunk.cutReason, .length)
            XCTAssertLessThanOrEqual(chunk.duration, 8.0)
            XCTAssertGreaterThanOrEqual(chunk.duration, 7.0)
        }
        XCTAssertEqual(chunks[0].start, 0)
        let rest = chunker.flush()
        XCTAssertNotNil(rest)
        chunks += [rest].compactMap { $0 }
        XCTAssertEqual(chunks.map(\.duration).reduce(0, +), 60, accuracy: 0.02, "nothing lost or duplicated")
        for (previous, next) in zip(chunks, chunks.dropFirst()) {
            XCTAssertEqual(next.start, previous.start + previous.duration, accuracy: 0.001)
        }
    }

    // MARK: - Short chunks for live latency

    func testContinuousSpeechNeverExceedsEightSeconds() {
        var chunker = SpeechChunker(source: .me)
        // 40 s of speech with only 0.12 s gaps (shorter than any pause threshold).
        var audio: [Float] = []
        for _ in 0..<16 { audio += speech(2.38) + silence(0.12) }
        var chunks = chunker.append(audio)
        if let rest = chunker.flush() { chunks.append(rest) }
        XCTAssertGreaterThanOrEqual(chunks.count, 5)
        for chunk in chunks { XCTAssertLessThanOrEqual(chunk.duration, 8.01) }
        // Chunks tile the stream: each starts where the previous one ended.
        for (previous, next) in zip(chunks, chunks.dropFirst()) {
            XCTAssertEqual(next.start, previous.start + previous.duration, accuracy: 0.011)
        }
    }

    func testLengthSplitLandsInTheQuietestFrameOfTheLastSecond() {
        var chunker = SpeechChunker(source: .me)
        // A word gap (0.15 s, too short to cut) at 7.3 s; the limit is reached at 8 s.
        var chunks = chunker.append(speech(7.3) + silence(0.15) + speech(3))
        XCTAssertEqual(chunks.count, 1)
        XCTAssertEqual(chunks[0].cutReason, .length)
        XCTAssertEqual(chunks[0].duration, 7.45, accuracy: 0.02, "split at the end of the gap, not mid-word at 8 s")
        chunks += chunker.append(silence(1))
        XCTAssertEqual(chunks.count, 2)
        XCTAssertEqual(chunks[1].start, 7.45, accuracy: 0.02)
        XCTAssertEqual(chunks[1].cutReason, .pause)
    }

    func testAfterFiveSecondsAShortBreathCuts() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(speech(3) + silence(0.25) + speech(1))
        XCTAssertTrue(chunks.isEmpty, "0.25 s is not a pause before 5 s")
        chunks += chunker.append(speech(1.5) + silence(0.25))
        XCTAssertEqual(chunks.count, 1, "after 5 s a 0.2 s breath ends the chunk")
        XCTAssertEqual(chunks[0].cutReason, .pause)
        XCTAssertEqual(chunks[0].duration, 5.95, accuracy: 0.05)
    }

    func testRecordingEndIsNotReportedAsALengthCut() {
        var chunker = SpeechChunker(source: .me)
        _ = chunker.append(speech(3))
        let last = chunker.flush()
        XCTAssertEqual(last?.cutReason, .end)
        XCTAssertEqual(last?.cutByLength, false)
    }

    func testGapCutIsLabelled() {
        var chunker = SpeechChunker(source: .me)
        _ = chunker.append(speech(3), at: 0)
        let chunks = chunker.append(speech(1), at: 5)
        XCTAssertEqual(chunks.first?.cutReason, .gap)
    }

    func testTinyBlipIsDropped() {
        var chunker = SpeechChunker(source: .me)
        _ = chunker.append(speech(0.2))
        XCTAssertNil(chunker.flush())
    }

    func testOddSizedAppendsKeepTiming() {
        var chunker = SpeechChunker(source: .me)
        var chunks: [AudioChunk] = []
        let audio = silence(2) + speech(3) + silence(1)
        var index = 0
        let sizes = [37, 513, 1_000, 4_096, 7]
        var i = 0
        while index < audio.count {
            let size = min(sizes[i % sizes.count], audio.count - index)
            chunks += chunker.append(Array(audio[index..<(index + size)]))
            index += size
            i += 1
        }
        XCTAssertEqual(chunks.count, 1)
        XCTAssertEqual(chunks[0].start, 1.7, accuracy: 0.02)
        XCTAssertEqual(chunker.totalSamples, audio.count - audio.count % 160)
    }

    // MARK: - Timeline alignment

    func testTimestampsMatchingTheClockChangeNothing() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(silence(1), at: 0)
        chunks += chunker.append(speech(3), at: 1.0)
        chunks += chunker.append(silence(1), at: 4.0)
        XCTAssertEqual(chunks.count, 1)
        XCTAssertEqual(chunks[0].start, 0.7, accuracy: 0.02)
    }

    func testSmallJitterIsIgnored() {
        var chunker = SpeechChunker(source: .me)
        _ = chunker.append(silence(1), at: 0)
        _ = chunker.append(speech(1), at: 1.1)
        XCTAssertEqual(chunker.totalSamples, 2 * rate, "0.1 s ahead is jitter, not a gap")
    }

    func testLateStartShiftsTheClock() {
        // System audio starts 0.6 s after the session clock.
        var chunker = SpeechChunker(source: .them)
        var chunks = chunker.append(speech(3), at: 0.6)
        chunks += chunker.append(silence(1), at: 3.6)
        XCTAssertEqual(chunks.count, 1)
        XCTAssertEqual(chunks[0].start, 0.6, accuracy: 0.02)
    }

    func testGapAfterDeviceRestartKeepsLaterChunksOnTime() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(speech(3), at: 0)
        // 2 s of audio lost while the device restarted; speech resumes at 5 s.
        chunks += chunker.append(speech(3), at: 5)
        chunks += chunker.append(silence(1), at: 8)
        XCTAssertEqual(chunks.count, 2, "the gap closes the utterance in front of it")
        XCTAssertEqual(chunks[0].start, 0, accuracy: 0.02)
        XCTAssertEqual(chunks[0].duration, 3, accuracy: 0.02)
        XCTAssertEqual(chunks[1].start, 5, accuracy: 0.02)
    }

    func testClockRunningAheadIsNotRewound() {
        var chunker = SpeechChunker(source: .me)
        _ = chunker.append(silence(2), at: 0)
        _ = chunker.append(silence(1), at: 1)
        XCTAssertEqual(chunker.totalSamples, 3 * rate)
    }

    func testSessionClockConvertsHostTime() {
        let start = AudioGetCurrentHostTime()
        let oneSecond = AudioConvertNanosToHostTime(1_000_000_000)
        XCTAssertEqual(SessionClock.seconds(hostTime: start + oneSecond, since: start), 1, accuracy: 0.001)
        XCTAssertEqual(SessionClock.seconds(hostTime: start - 1, since: start), 0)
    }
}
