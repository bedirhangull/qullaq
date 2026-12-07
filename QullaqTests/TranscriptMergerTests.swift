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

    // MARK: Fuzzy echo (say sentences only; Whisper writes the speaker's sound differently on the mic)

    private let sayThem = "3DS hatasını iOS'ta tekrar ürettebildim, sadece Safari'de oluyor."

    /// 2026-12-03: a mic echo of this `say` sentence was kept because Whisper wrote it differently
    /// on the two lanes; word containment fell below 0.6. Trigram containment catches it.
    func testEchoWrittenDifferentlyByWhisperIsDropped() {
        let variants = [
            "Üç de es hatasını ayosta tekrar üretebildim sadece Safaride",   // words 0.44, trigrams 0.80
            "Üç DS hatasını iOS'da tekrar üretebildim",                      // words 0.43, trigrams 0.81
        ]
        for mic in variants {
            let words = TranscriptMerger.tokens(mic)
            XCTAssertLessThan(TranscriptMerger.containment(of: words, in: TranscriptMerger.tokens(sayThem)), TranscriptMerger.echoContainment,
                              "the old word rule alone misses it: \(mic)")
            let merged = TranscriptMerger.merge([seg(.them, 3.0, 6.3, sayThem), seg(.me, 2.6, 6.8, mic)])
            XCTAssertEqual(merged.map(\.source), [.them], mic)
        }
        // Both lanes off the original text.
        let both = TranscriptMerger.merge([
            seg(.them, 9.4, 14.1, "Üç de es hatasını iOS ta tekrar ürettim, sadece Safaride oluyo."),
            seg(.me, 9.0, 14.5, "3 DS hatasını İOS'ta tekrar üretebildim. Sadece Safari'de oluyor."),
        ])
        XCTAssertEqual(both.map(\.source), [.them])
    }

    /// Real speech must survive: short replies, the same topic in other words, a reply that
    /// shares a word, all at the same moment as the other side.
    func testFuzzyMatchKeepsRealSpeech() {
        let replies = [
            "evet",
            "tamam anladım",
            "Safari'deki ödeme hatasını bu hafta kapatalım",       // same topic: trigrams 0.32
            "iOS tarafını ben test ederim, Safari'yi de denerim",   // same topic: trigrams 0.28
            "Perşembe olmaz, Cuma'ya yetişir mi",
        ]
        for reply in replies {
            let merged = TranscriptMerger.merge([seg(.them, 3.0, 6.3, sayThem), seg(.me, 3.2, 6.0, reply)])
            XCTAssertEqual(merged.count, 2, "kept: \(reply)")
        }
        let s2 = "Onboarding'deki takvim iznini ben alırım, Perşembe'ye yetişir."
        let merged = TranscriptMerger.merge([seg(.them, 0, 4, s2), seg(.me, 0.5, 4.2, "Perşembe olmaz, Cuma ya yetişir mi")])
        XCTAssertEqual(merged.count, 2)
    }

    func testFuzzyEchoNeedsTheSameMoment() {
        // The same written-differently sentence long after is a person repeating it, not echo.
        let merged = TranscriptMerger.merge([seg(.them, 3.0, 6.3, sayThem), seg(.me, 20, 24, "Üç DS hatasını iOS'da tekrar üretebildim")])
        XCTAssertEqual(merged.count, 2)
    }

    func testTrigramContainment() {
        let words = TranscriptMerger.tokens("Safari'de")
        XCTAssertEqual(TranscriptMerger.trigramContainment(of: words, in: TranscriptMerger.tokens("Safaride")), 1, "suffix split or attached")
        XCTAssertEqual(TranscriptMerger.trigramContainment(of: [], in: words), 0)
        XCTAssertEqual(TranscriptMerger.trigrams("abcd"), ["abc", "bcd"])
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
