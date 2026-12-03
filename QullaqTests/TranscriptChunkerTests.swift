//
//  TranscriptChunkerTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class TranscriptChunkerTests: XCTestCase {
    private let names = SpeakerNames(me: "Bedirhan", them: "Karşı taraf")

    private func segment(_ source: TranscriptSource, _ start: TimeInterval, _ text: String) -> TranscriptSegment {
        TranscriptSegment(source: source, start: start, end: start + 2, text: text)
    }

    private func words(_ count: Int, _ word: String = "kelime") -> String {
        Array(repeating: word, count: count).joined(separator: " ")
    }

    func testEmptyInputHasNoChunks() {
        XCTAssertTrue(TranscriptChunker.chunks(from: [], names: names).isEmpty)
        XCTAssertTrue(TranscriptChunker.chunks(from: [segment(.me, 0, "   ")], names: names).isEmpty)
    }

    func testConsecutiveSameSpeakerSegmentsAreMerged() {
        let segments = [
            segment(.me, 0, "Merhaba,"),
            segment(.me, 2, "invite maili bozuk."),
            segment(.them, 5, "Tamam bakarım."),
            segment(.me, 9, "Teşekkürler."),
        ]
        let lines = TranscriptChunker.lines(from: segments)
        XCTAssertEqual(lines.count, 3)
        XCTAssertEqual(lines[0].text, "Merhaba, invite maili bozuk.")
        XCTAssertEqual(lines[0].end, 4)
        XCTAssertEqual(lines[1].source, .them)
    }

    func testSegmentsAreSortedByTimeAcrossSources() {
        let segments = [
            segment(.them, 10, "ikinci"),
            segment(.me, 1, "birinci"),
        ]
        let text = TranscriptChunker.chunks(from: segments, names: names)[0].text
        XCTAssertEqual(text, "[00:01] Bedirhan: birinci\n[00:10] Karşı taraf: ikinci")
    }

    func testTimestampFormatting() {
        XCTAssertEqual(TranscriptTime.format(0), "00:00")
        XCTAssertEqual(TranscriptTime.format(65.9), "01:05")
        XCTAssertEqual(TranscriptTime.format(3725), "1:02:05")
    }

    func testLongTranscriptSplitsWithOverlap() {
        // Alternate speakers so every segment is its own line of 100 words.
        var segments: [TranscriptSegment] = []
        for i in 0..<10 {
            segments.append(segment(i.isMultiple(of: 2) ? .me : .them, TimeInterval(i * 30), words(100, "w\(i)")))
        }
        let chunks = TranscriptChunker.chunks(from: segments, names: names, maxWords: 300, overlapLines: 1)
        XCTAssertGreaterThan(chunks.count, 1)
        XCTAssertEqual(chunks.map(\.index), Array(0..<chunks.count))

        // Each chunk after the first starts with the last line of the previous one.
        for i in 1..<chunks.count {
            let previousLast = chunks[i - 1].text.split(separator: "\n").last
            let currentFirst = chunks[i].text.split(separator: "\n").first
            XCTAssertEqual(previousLast, currentFirst)
        }
        // Every line appears somewhere.
        let all = chunks.map(\.text).joined(separator: "\n")
        for i in 0..<10 { XCTAssertTrue(all.contains("w\(i)")) }
        // No chunk grows past maxWords plus the carried overlap.
        for chunk in chunks {
            let lineCount = chunk.text.split(separator: "\n").count
            XCTAssertLessThanOrEqual(lineCount, 4)
        }
        XCTAssertEqual(chunks.first?.startTime, 0)
        XCTAssertEqual(chunks.last?.endTime, 272)
    }

    func testSingleOversizedLineStillProducesOneChunk() {
        let chunks = TranscriptChunker.chunks(from: [segment(.me, 0, words(400))], names: names, maxWords: 100)
        XCTAssertEqual(chunks.count, 1)
    }

    func testMergedLinesAreCappedSoTimestampsStayUseful() {
        let segments = (0..<5).map { segment(.me, TimeInterval($0 * 10), words(60)) }
        let lines = TranscriptChunker.lines(from: segments)
        XCTAssertGreaterThan(lines.count, 1)
    }
}
