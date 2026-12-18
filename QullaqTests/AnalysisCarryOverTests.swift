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
