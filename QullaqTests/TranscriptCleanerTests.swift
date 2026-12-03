//
//  TranscriptCleanerTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class TranscriptCleanerTests: XCTestCase {
    private let names = SpeakerNames(me: "Ben", them: "Karşı taraf")

    private func seg(_ source: TranscriptSource, _ start: TimeInterval, _ text: String) -> TranscriptSegment {
        TranscriptSegment(source: source, start: start, end: start + 2, text: text)
    }

    private func issue(_ identifier: String, _ title: String) -> LinearIssue {
        LinearIssue(id: identifier, identifier: identifier, title: title, description: nil, url: "", stateName: nil,
                    stateType: nil, priority: nil, teamKey: nil, teamId: nil, projectName: nil, assigneeName: nil, labels: [])
    }

    private var dictionary: CleanupDictionary {
        CleanupDictionary(people: ["Sara Yılmaz", "Ben", "  "], issues: [issue("HRP-684", "Invite mail")])
    }

    // MARK: Batching

    func testBatchesSplitAtSegmentBoundariesWithGlobalIds() {
        let segments = (0..<5).map { seg(.me, Double($0), "bir iki üç dört") } // 4 words each
        let batches = TranscriptCleaner.batches(segments, wordsPerBatch: 8)
        XCTAssertEqual(batches.map(\.ids), [["s0", "s1"], ["s2", "s3"], ["s4"]])
        XCTAssertEqual(batches.flatMap(\.segments), segments)
    }

    func testOversizedSegmentGetsItsOwnBatch() {
        let segments = [seg(.me, 0, String(repeating: "kelime ", count: 50)), seg(.them, 1, "kısa")]
        XCTAssertEqual(TranscriptCleaner.batches(segments, wordsPerBatch: 10).map(\.ids), [["s0"], ["s1"]])
    }

    // MARK: Applying

    func testEditReplacesTextAndKeepsSpeakerAndTime() {
        let segments = [seg(.them, 3, "hrp 684 deki invayt meyli yarın çıkıyor"), seg(.me, 6, "Tamam.")]
        let result = TranscriptCleaner.apply(
            [CleanupEdit(id: "s0", text: "HRP-684'teki invite maili yarın çıkıyor.")],
            to: segments, dictionary: dictionary
        )
        XCTAssertEqual(result.applied, 1)
        XCTAssertEqual(result.segments[0].text, "HRP-684'teki invite maili yarın çıkıyor.")
        XCTAssertEqual(result.segments[0].id, segments[0].id)
        XCTAssertEqual(result.segments[0].source, .them)
        XCTAssertEqual(result.segments[0].start, 3)
        XCTAssertEqual(result.segments[1], segments[1])
    }

    func testUnknownDuplicateAndMalformedIdsAreRejected() {
        let segments = [seg(.me, 0, "merhaba herkese")]
        let result = TranscriptCleaner.apply(
            [
                CleanupEdit(id: "s0", text: "Merhaba herkese."),
                CleanupEdit(id: "s0", text: "Selam herkese."),
                CleanupEdit(id: "s9", text: "x"),
                CleanupEdit(id: "0", text: "x"),
            ],
            to: segments, dictionary: dictionary
        )
        XCTAssertEqual(result.applied, 1)
        XCTAssertEqual(result.rejected, 3)
        XCTAssertEqual(result.segments[0].text, "Merhaba herkese.")
    }

    func testUnchangedEditIsNotCounted() {
        let segments = [seg(.me, 0, "Merhaba.")]
        let result = TranscriptCleaner.apply([CleanupEdit(id: "s0", text: " Merhaba. ")], to: segments, dictionary: dictionary)
        XCTAssertEqual(result.applied, 0)
        XCTAssertEqual(result.rejected, 0)
    }

    // MARK: Validation

    func testNumbersMustNotChange() {
        XCTAssertFalse(TranscriptCleaner.isSafe(original: "toplantı 15'te", edited: "toplantı 16'da", allowedIdentifiers: []))
        XCTAssertFalse(TranscriptCleaner.isSafe(original: "bütçe 300 bin", edited: "bütçe bin", allowedIdentifiers: []))
        XCTAssertTrue(TranscriptCleaner.isSafe(original: "toplanti 15te", edited: "Toplantı 15'te.", allowedIdentifiers: []))
    }

    func testRewritesAndSummariesAreRejected() {
        let original = "şimdi şöyle bir şey var bu invite maili aslında yarın sabah çıkacaktı ama testler bitmedi"
        XCTAssertFalse(TranscriptCleaner.isSafe(original: original, edited: "Mail ertelendi.", allowedIdentifiers: []))
        XCTAssertFalse(TranscriptCleaner.isSafe(
            original: original,
            edited: "Davet e-postasının gönderimi, testlerin tamamlanmaması nedeniyle ertelenmek zorunda kalındı",
            allowedIdentifiers: []
        ))
    }

    func testEmptyEditIsRejected() {
        XCTAssertFalse(TranscriptCleaner.isSafe(original: "merhaba", edited: "", allowedIdentifiers: []))
    }

    func testIdentifiersCanBeFixedButNotInvented() {
        let allowed = ["HRP-684"]
        XCTAssertTrue(TranscriptCleaner.isSafe(original: "hrp 684 bitti mi", edited: "HRP-684 bitti mi?", allowedIdentifiers: allowed))
        XCTAssertFalse(TranscriptCleaner.isSafe(original: "invite maili bitti mi", edited: "HRP-777 bitti mi?", allowedIdentifiers: allowed))
        XCTAssertFalse(TranscriptCleaner.isSafe(original: "HRP-684 bitti mi", edited: "bitti mi?", allowedIdentifiers: allowed))
    }

    func testNumbersWithWordsAreNotIdentifiers() {
        XCTAssertEqual(TranscriptCleaner.identifiers(in: "saat 15 sprint 3", teamKeys: ["HRP"]), [])
        XCTAssertEqual(TranscriptCleaner.identifiers(in: "hrp 684 ve ABC-12", teamKeys: ["HRP"]), ["HRP-684", "ABC-12"])
        XCTAssertTrue(TranscriptCleaner.isSafe(original: "sat 15 te", edited: "saat 15'te", allowedIdentifiers: ["HRP-684"]))
    }

    // MARK: Prompt

    func testUserPromptCarriesIdsDictionaryAndSpeakers() {
        let segments = [seg(.them, 65, "invayt meyli"), seg(.me, 70, "tamam")]
        let batch = TranscriptCleaner.batches(segments).first!
        let prompt = TranscriptCleaner.user(batch: batch, dictionary: dictionary, names: names)
        XCTAssertTrue(prompt.contains("s0 [01:05] Karşı taraf: invayt meyli"))
        XCTAssertTrue(prompt.contains("s1 [01:10] Ben: tamam"))
        XCTAssertTrue(prompt.contains("Kişiler: Sara Yılmaz, Ben"))
        XCTAssertTrue(prompt.contains("- HRP-684 Invite mail"))
    }

    func testSchemaIsClosedAndDecodes() throws {
        let edits = try XCTUnwrap((TranscriptCleaner.schema["properties"] as? [String: Any])?["edits"] as? [String: Any])
        let item = try XCTUnwrap(edits["items"] as? [String: Any])
        XCTAssertEqual(item["additionalProperties"] as? Bool, false)
        XCTAssertEqual(item["required"] as? [String], ["id", "text"])
        let output = try JSONDecoder().decode(CleanupOutput.self, from: Data(#"{"edits":[{"id":"s3","text":"Merhaba."}]}"#.utf8))
        XCTAssertEqual(output.edits, [CleanupEdit(id: "s3", text: "Merhaba.")])
    }
}
