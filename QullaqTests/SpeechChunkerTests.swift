//
//  SpeechChunkerTests.swift
//  QullaqTests
//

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

    func testShortPauseDoesNotCut() {
        var chunker = SpeechChunker(source: .me)
        var chunks = chunker.append(speech(2.5))
        chunks += chunker.append(silence(0.3))
        chunks += chunker.append(speech(1))
        XCTAssertTrue(chunks.isEmpty)
    }

    func testLongSpeechIsCutAtMaximum() {
        var chunker = SpeechChunker(source: .me)
        let chunks = chunker.append(speech(60))
        XCTAssertEqual(chunks.count, 2)
        XCTAssertEqual(chunks[0].duration, 28, accuracy: 0.05)
        XCTAssertEqual(chunks[1].start, 28, accuracy: 0.05)
        let rest = chunker.flush()
        XCTAssertNotNil(rest)
        XCTAssertEqual(rest?.duration ?? 0, 4, accuracy: 0.05)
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
}
