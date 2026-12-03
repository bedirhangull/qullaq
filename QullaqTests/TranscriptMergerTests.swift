//
//  TranscriptMergerTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class TranscriptMergerTests: XCTestCase {
    private func seg(_ source: TranscriptSource, _ start: TimeInterval, _ end: TimeInterval, _ text: String) -> TranscriptSegment {
        TranscriptSegment(source: source, start: start, end: end, text: text)
    }

    func testEchoOfTheOtherSideIsDropped() {
        let segments = [
            seg(.them, 10, 14, "Davet maili yarın sabah çıkacak, testleri bitirdik."),
            seg(.me, 10.3, 14.2, "davet maili yarın sabah çıkacak testleri bitirdik"),
        ]
        let merged = TranscriptMerger.merge(segments)
        XCTAssertEqual(merged.map(\.source), [.them])
    }

    func testNoisyPartialEchoIsDropped() {
        // Whisper hears the echo a bit differently; most words still match.
        let segments = [
            seg(.them, 20, 25, "Şimdi ödeme ekranındaki hatayı konuşalım mı?"),
            seg(.me, 20.4, 25.5, "simdi odeme ekranindaki hatayi konusalim"),
        ]
        XCTAssertEqual(TranscriptMerger.merge(segments).count, 1)
    }

    func testEchoAcrossTwoOtherSegmentsIsDropped() {
        let segments = [
            seg(.them, 0, 3, "Sprint planlamasını"),
            seg(.them, 3, 6, "perşembeye alalım bence"),
            seg(.me, 1, 6.5, "sprint planlamasını perşembeye alalım bence"),
        ]
        XCTAssertEqual(TranscriptMerger.merge(segments).map(\.source), [.them, .them])
    }

    func testOwnSpeechAtTheSameTimeIsKept() {
        let segments = [
            seg(.them, 10, 14, "Davet maili yarın sabah çıkacak."),
            seg(.me, 11, 13, "Bekle, staging ortamında hâlâ hata var."),
        ]
        XCTAssertEqual(TranscriptMerger.merge(segments).count, 2)
    }

    func testSameWordsLongAfterAreNotEcho() {
        let segments = [
            seg(.them, 10, 14, "Davet maili yarın sabah çıkacak."),
            seg(.me, 40, 44, "Davet maili yarın sabah çıkacak."),
        ]
        XCTAssertEqual(TranscriptMerger.merge(segments).count, 2)
    }

    func testShortRepliesAreKept() {
        let segments = [
            seg(.them, 5, 6, "Tamam evet."),
            seg(.me, 5.2, 6, "Tamam evet."),
        ]
        XCTAssertEqual(TranscriptMerger.merge(segments).count, 2)
    }

    func testOnlyMicrophoneSegmentsAreEverDropped() {
        let segments = [
            seg(.me, 10, 14, "Davet maili yarın sabah çıkacak."),
            seg(.them, 10.2, 14, "Davet maili yarın sabah çıkacak."),
        ]
        let merged = TranscriptMerger.merge(segments)
        XCTAssertEqual(merged.map(\.source), [.them], "the echo is the mic copy, whichever comes first")
    }

    func testOverlappingTurnsAreOrderedByTime() {
        let segments = [
            seg(.them, 0, 5, "Bu sprintte"),
            seg(.them, 5, 10, "üç iş var"),
            seg(.me, 7, 8, "hangileri"),
            seg(.them, 10, 15, "invite, ödeme ve rapor"),
        ]
        let shuffled = [segments[3], segments[2], segments[0], segments[1]]
        XCTAssertEqual(TranscriptMerger.merge(shuffled).map(\.text), segments.map(\.text))
    }

    func testOrderingIsStableForEqualTimes() {
        let a = seg(.me, 3, 4, "a")
        let b = seg(.them, 3, 4, "b")
        XCTAssertEqual(TranscriptMerger.ordered([a, b]).map(\.text), ["a", "b"])
        XCTAssertEqual(TranscriptMerger.ordered([b, a]).map(\.text), ["b", "a"])
    }

    func testMergeIsIdempotent() {
        let segments = [
            seg(.them, 10, 14, "Davet maili yarın sabah çıkacak."),
            seg(.me, 10.3, 14.2, "davet maili yarın sabah çıkacak"),
            seg(.me, 16, 18, "Tamam o zaman ben de testleri yazarım."),
        ]
        let once = TranscriptMerger.merge(segments)
        XCTAssertEqual(TranscriptMerger.merge(once), once)
    }

    func testTokensFoldTurkishAndPunctuation() {
        XCTAssertEqual(TranscriptMerger.tokens("Şimdi, ÖDEME ekranı?"), ["simdi", "odeme", "ekrani"])
    }

    func testChunkerLinesUseMergedTimeline() {
        let segments = [
            seg(.them, 10, 14, "Davet maili yarın sabah çıkacak."),
            seg(.me, 10.3, 14.2, "davet maili yarın sabah çıkacak"),
            seg(.me, 15, 17, "Süper, teşekkürler herkese."),
        ]
        let lines = TranscriptChunker.lines(from: segments)
        XCTAssertEqual(lines.map(\.source), [.them, .me])
        XCTAssertEqual(lines.last?.text, "Süper, teşekkürler herkese.")
    }
}
