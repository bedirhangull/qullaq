//
//  LinearCommentFormatterTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class LinearCommentFormatterTests: XCTestCase {
    private func session() -> MeetingSession {
        var session = MeetingSession(
            title: "Sprint planlama",
            startedAt: Date(timeIntervalSince1970: 1_796_000_000),
            mode: .meeting
        )
        session.endedAt = session.startedAt.addingTimeInterval(1800)
        session.calendarEvent = CalendarEventInfo(
            id: "evt",
            title: "Sprint planlama",
            start: session.startedAt,
            end: session.startedAt.addingTimeInterval(1800),
            attendees: [CalendarAttendee(name: "Sara Yılmaz", email: "sara@example.com")]
        )
        return session
    }

    private func context(withQuotes: Bool = true) -> TaskContext {
        TaskContext(
            issueId: "uuid-1",
            issueIdentifier: "HRP-12",
            issueTitle: "Davet maili",
            issueURL: "https://linear.app/x/issue/HRP-12",
            relevance: .high,
            summary: "Davet maili cuma günü düzeltilecek.",
            decisions: ["Şablon sadeleşecek", "  "],
            requirements: [],
            openQuestions: ["Türkçe metni kim yazacak?"],
            actionItems: [ActionItem(text: "Şablonu güncelle", owner: "Sara"), ActionItem(text: "Test et", owner: nil)],
            quotes: withQuotes ? [Quote(speaker: "Sara", text: "Cumaya yetişir", timestamp: "12:03")] : [],
            postedCommentURL: nil
        )
    }

    func testCommentContainsFilledSectionsOnly() {
        let body = LinearCommentFormatter.comment(for: context(), session: session())
        XCTAssertTrue(body.hasPrefix("### qullaq toplantı notu: Sprint planlama"))
        XCTAssertTrue(body.contains("Davet maili cuma günü düzeltilecek."))
        XCTAssertTrue(body.contains("**Kararlar**\n- Şablon sadeleşecek"))
        XCTAssertFalse(body.contains("**Gereksinimler**"), "empty section must be left out")
        XCTAssertTrue(body.contains("**Açık sorular**"))
        XCTAssertTrue(body.contains("- [ ] Şablonu güncelle (Sara)"))
        XCTAssertTrue(body.contains("- [ ] Test et\n") || body.hasSuffix("- [ ] Test et"))
        XCTAssertTrue(body.contains("> \"Cumaya yetişir\" — Sara, 12:03"))
        XCTAssertTrue(body.contains("Sara Yılmaz"))
        XCTAssertFalse(body.contains("- \n"), "blank bullets must be dropped")
    }

    func testCommentWithoutQuotesHasNoQuoteSection() {
        let body = LinearCommentFormatter.comment(for: context(withQuotes: false), session: session())
        XCTAssertFalse(body.contains("**Alıntılar**"))
    }

    func testIssueDescriptionCarriesSource() {
        let suggestion = TaskSuggestion(title: "Onboarding videosu", description: "Yeni müşteriler için 2 dakikalık video.")
        let body = LinearCommentFormatter.issueDescription(for: suggestion, session: session())
        XCTAssertTrue(body.hasPrefix("Yeni müşteriler için 2 dakikalık video."))
        XCTAssertTrue(body.contains("Kaynak:"))
        XCTAssertTrue(body.contains("qullaq"))
    }

    func testMarkdownExportIncludesAnalysisAndTranscript() {
        var session = session()
        session.segments = [TranscriptSegment(source: .me, start: 3, end: 5, text: "Davet maili bozuk.")]
        session.analysis = MeetingAnalysis(
            summary: "Kısa özet.",
            decisions: ["Cuma teslim"],
            taskContexts: [context()],
            newTaskSuggestions: [TaskSuggestion(title: "Video", description: "Çek.")],
            generatedAt: session.startedAt,
            generatedBy: "claude-code:claude-opus-5-5"
        )
        let markdown = TranscriptFormatter.markdown(for: session, names: SpeakerNames(me: "Bedirhan", them: "Karşı taraf"))
        XCTAssertTrue(markdown.hasPrefix("# Sprint planlama"))
        XCTAssertTrue(markdown.contains("## Özet\n\nKısa özet."))
        XCTAssertTrue(markdown.contains("### [HRP-12](https://linear.app/x/issue/HRP-12) · Davet maili"))
        XCTAssertTrue(markdown.contains("## Yeni görev önerileri"))
        XCTAssertTrue(markdown.contains("[00:03] Bedirhan: Davet maili bozuk."))
    }
}
