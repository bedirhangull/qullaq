//
//  AnalysisCarryOverTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class AnalysisCarryOverTests: XCTestCase {
    private func context(_ identifier: String, posted: String? = nil) -> TaskContext {
        TaskContext(
            issueId: "id-\(identifier)", issueIdentifier: identifier, issueTitle: identifier, issueURL: nil,
            relevance: .high, summary: "", decisions: [], requirements: [], openQuestions: [],
            actionItems: [], quotes: [], postedCommentURL: posted
        )
    }

    private func analysis(_ contexts: [TaskContext], _ suggestions: [TaskSuggestion] = []) -> MeetingAnalysis {
        MeetingAnalysis(summary: "", decisions: [], taskContexts: contexts, newTaskSuggestions: suggestions,
                        generatedAt: Date(), generatedBy: "test")
    }

    func testPostedCommentSurvivesReanalyze() {
        let old = analysis([context("HRP-684", posted: "https://linear.app/c/1"), context("HRP-700")])
        let new = analysis([context("hrp-684"), context("HRP-700"), context("HRP-701")])
        let merged = AnalysisCarryOver.apply(old: old, to: new)
        XCTAssertEqual(merged.taskContexts.map(\.postedCommentURL), ["https://linear.app/c/1", nil, nil])
    }

    func testCreatedIssueSurvivesReworded() {
        var created = TaskSuggestion(title: "Ödeme hatası raporu", description: "")
        created.createdIssueIdentifier = "HRP-900"
        created.createdIssueURL = "https://linear.app/i/HRP-900"
        let old = analysis([], [created, TaskSuggestion(title: "Başka iş", description: "")])
        let new = analysis([], [TaskSuggestion(title: "ödeme  hatası raporu!", description: "yeni açıklama")])

        let merged = AnalysisCarryOver.apply(old: old, to: new)
        XCTAssertEqual(merged.newTaskSuggestions.count, 1)
        XCTAssertEqual(merged.newTaskSuggestions[0].createdIssueIdentifier, "HRP-900")
        XCTAssertEqual(merged.newTaskSuggestions[0].description, "yeni açıklama")
    }

    func testCreatedIssueIsKeptWhenNoLongerSuggested() {
        var created = TaskSuggestion(title: "Eski iş", description: "")
        created.createdIssueIdentifier = "HRP-901"
        let merged = AnalysisCarryOver.apply(old: analysis([], [created]), to: analysis([], [TaskSuggestion(title: "Yeni iş", description: "")]))
        XCTAssertEqual(merged.newTaskSuggestions.map(\.title), ["Yeni iş", "Eski iş"])
        XCTAssertEqual(merged.newTaskSuggestions.last?.createdIssueIdentifier, "HRP-901")
    }

    func testNoOldAnalysisChangesNothing() {
        let new = analysis([context("HRP-1")])
        XCTAssertEqual(AnalysisCarryOver.apply(old: nil, to: new), new)
    }

    func testLegacyFixturePostStateSurvives() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(MeetingSession.self, from: Data(LegacySessionFixture.json.utf8))
        let fresh = analysis([context("HRP-684")])
        let merged = AnalysisCarryOver.apply(old: legacy.analysis, to: fresh)
        XCTAssertEqual(merged.taskContexts.first?.postedCommentURL, "https://linear.app/x/issue/HRP-684#comment-1")
    }
}

final class AnalysisCarryOverLinearTaskTests: XCTestCase {
    private func analysis(_ tasks: [MeetingTask]) -> MeetingAnalysis {
        MeetingAnalysis(summary: "", decisions: [], taskContexts: [], newTaskSuggestions: [], tasks: tasks, generatedAt: Date(), generatedBy: "test")
    }

    func testLinearSendSurvivesReanalyze() {
        var issue = MeetingTask(title: "Ödeme hatası", category: .bug, owner: nil, quote: nil)
        issue.apply(.issue(LinearCreatedIssue(id: "i1", identifier: "ENG-1", url: "https://l/ENG-1")))
        issue.notionPageID = "p1"
        var comment = MeetingTask(title: "Rapor", category: .followUp, owner: nil, quote: nil)
        comment.linearIssueIdentifier = "HRP-5"
        comment.apply(.comment(issueID: "x", LinearCreatedComment(id: "c1", url: "https://l/c1")))
        var gone = MeetingTask(title: "Artık yok", category: .other, owner: nil, quote: nil)
        gone.apply(.issue(LinearCreatedIssue(id: "i2", identifier: "ENG-2", url: "https://l/ENG-2")))
        let old = analysis([issue, comment, gone, MeetingTask(title: "Gönderilmedi", category: .other, owner: nil, quote: nil)])

        let new = analysis([
            MeetingTask(title: "ödeme  hatası!", category: .bug, owner: "Sara", quote: nil),
            MeetingTask(title: "Rapor", category: .followUp, owner: nil, quote: nil),
            MeetingTask(title: "Yeni görev", category: .feature, owner: nil, quote: nil),
        ])
        let merged = AnalysisCarryOver.apply(old: old, to: new).tasks ?? []
        XCTAssertEqual(merged.map(\.title), ["ödeme  hatası!", "Rapor", "Yeni görev", "Artık yok"])
        XCTAssertEqual(merged[0].linearCreatedIssueIdentifier, "ENG-1")
        XCTAssertEqual(merged[0].notionPageID, "p1")
        XCTAssertEqual(merged[1].linearCommentID, "c1")
        XCTAssertEqual(merged[1].linearIssueIdentifier, "HRP-5")
        XCTAssertFalse(merged[2].isSentToLinear)
        XCTAssertTrue(merged[3].isSentToLinear, "a sent task the new analysis lost is kept")
    }
}
