//
//  AnalysisDecodingTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class AnalysisDecodingTests: XCTestCase {
    private let issues = [
        LinearIssue(id: "id-1", identifier: "HRP-1", title: "Davet maili", description: nil, url: "https://linear.app/i/HRP-1",
                    stateName: "Todo", stateType: "unstarted", priority: 2, teamKey: "HRP", teamId: "t1",
                    projectName: nil, assigneeName: "Bedirhan", labels: []),
        LinearIssue(id: "id-2", identifier: "HRP-2", title: "Skor kartı", description: "Uzun açıklama", url: "https://linear.app/i/HRP-2",
                    stateName: "In Progress", stateType: "started", priority: 1, teamKey: "HRP", teamId: "t1",
                    projectName: "AI", assigneeName: "Sara", labels: ["bug"]),
    ]

    func testMappingDropsUnknownIdentifiersSortsByRelevanceAndDedupes() throws {
        let json = """
        {
          "summary": " Toplantı özeti. ",
          "decisions": ["Cuma teslim", ""],
          "taskContexts": [
            {"issueIdentifier": "HRP-1", "relevance": "low", "summary": "Kısaca konuşuldu.", "decisions": [], "requirements": [],
             "openQuestions": [], "actionItems": [], "quotes": []},
            {"issueIdentifier": "hrp-2", "relevance": "high", "summary": "Detaylı.", "decisions": ["A"], "requirements": ["B"],
             "openQuestions": ["C?"], "actionItems": [{"text": "Yap", "owner": null}, {"text": " ", "owner": "x"}],
             "quotes": [{"speaker": "Sara", "text": "Evet", "timestamp": "[01:02]"}]},
            {"issueIdentifier": "HRP-999", "relevance": "high", "summary": "Uydurma", "decisions": [], "requirements": [],
             "openQuestions": [], "actionItems": [], "quotes": []},
            {"issueIdentifier": "HRP-2", "relevance": "medium", "summary": "Tekrar", "decisions": [], "requirements": [],
             "openQuestions": [], "actionItems": [], "quotes": []}
          ],
          "newTaskSuggestions": [{"title": "Video", "description": "Çek"}, {"title": "video", "description": "dup"}, {"title": " ", "description": "boş"}]
        }
        """
        let analysis = try TaskContextExtractor.makeAnalysis(
            from: Data(json.utf8), issues: issues, generatedBy: "test", now: Date(timeIntervalSince1970: 0)
        )
        XCTAssertEqual(analysis.summary, "Toplantı özeti.")
        XCTAssertEqual(analysis.decisions, ["Cuma teslim"])
        XCTAssertEqual(analysis.taskContexts.map(\.issueIdentifier), ["HRP-2", "HRP-1"])
        let top = analysis.taskContexts[0]
        XCTAssertEqual(top.issueId, "id-2")
        XCTAssertEqual(top.issueTitle, "Skor kartı")
        XCTAssertEqual(top.issueURL, "https://linear.app/i/HRP-2")
        XCTAssertEqual(top.relevance, .high)
        XCTAssertEqual(top.actionItems, [ActionItem(text: "Yap", owner: nil)])
        XCTAssertEqual(top.quotes.first?.timestamp, "01:02")
        XCTAssertEqual(analysis.newTaskSuggestions.map(\.title), ["Video"])
        XCTAssertEqual(analysis.generatedBy, "test")
    }

    func testInvalidJSONThrows() {
        XCTAssertThrowsError(try TaskContextExtractor.makeAnalysis(from: Data("{}".utf8), issues: issues, generatedBy: "t"))
    }

    /// Structured outputs require every object to be closed and fully required.
    func testSchemasAreStrict() {
        assertStrict(AnalysisSchemas.finalAnalysis, path: "final")
        assertStrict(AnalysisSchemas.chunkNotes, path: "chunk")
        XCTAssertNoThrow(try JSONSchemaEncoding.data(AnalysisSchemas.finalAnalysis))
    }

    private func assertStrict(_ schema: [String: Any], path: String) {
        if schema["type"] as? String == "object" {
            XCTAssertEqual(schema["additionalProperties"] as? Bool, false, path)
            let properties = schema["properties"] as? [String: Any] ?? [:]
            XCTAssertEqual(Set(schema["required"] as? [String] ?? []), Set(properties.keys), path)
            for (key, value) in properties {
                if let child = value as? [String: Any] { assertStrict(child, path: "\(path).\(key)") }
            }
        }
        if let items = schema["items"] as? [String: Any] {
            assertStrict(items, path: "\(path)[]")
        }
    }

    func testClaudeCLIOutputParsing() throws {
        let envelope = """
        {"type":"result","subtype":"success","is_error":false,"result":"{\\"fruit\\":\\"apple\\"}","structured_output":{"fruit":"apple"}}
        """
        let data = try ClaudeCLI.parsePrintOutput(Data(envelope.utf8))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: data) as? [String: String], ["fruit": "apple"])

        let fallback = """
        {"type":"result","is_error":false,"result":"İşte:\\n```json\\n{\\"a\\": 1}\\n```"}
        """
        let fallbackData = try ClaudeCLI.parsePrintOutput(Data(fallback.utf8))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: fallbackData) as? [String: Int], ["a": 1])

        let loggedOut = """
        {"type":"result","is_error":true,"result":"Not logged in · Please run /login"}
        """
        XCTAssertThrowsError(try ClaudeCLI.parsePrintOutput(Data(loggedOut.utf8))) { error in
            XCTAssertEqual(error as? ClaudeError, .notLoggedIn)
        }
    }

    func testMessagesAPIParsing() throws {
        let ok = """
        {"stop_reason":"end_turn","content":[{"type":"thinking","thinking":""},{"type":"text","text":"{\\"x\\":true}"}]}
        """
        let data = try AnthropicAPIClient.parseMessage(Data(ok.utf8))
        XCTAssertEqual(try JSONSerialization.jsonObject(with: data) as? [String: Bool], ["x": true])

        let refusal = """
        {"stop_reason":"refusal","stop_details":{"type":"refusal","category":"cyber"},"content":[]}
        """
        XCTAssertThrowsError(try AnthropicAPIClient.parseMessage(Data(refusal.utf8))) { error in
            XCTAssertEqual(error as? ClaudeError, .refusal("cyber"))
        }
        XCTAssertThrowsError(try AnthropicAPIClient.parseMessage(Data(#"{"stop_reason":"max_tokens","content":[]}"#.utf8))) { error in
            XCTAssertEqual(error as? ClaudeError, .truncated)
        }
    }

    func testAPIRequestShape() throws {
        let request = try AnthropicAPIClient.makeRequest(
            credential: .bearer("tok"), model: "claude-opus-5-5", effort: "high",
            system: "sys", user: "hi", schema: AnalysisSchemas.finalAnalysis
        )
        XCTAssertEqual(request.value(forHTTPHeaderField: "authorization"), "Bearer tok")
        XCTAssertNil(request.value(forHTTPHeaderField: "x-api-key"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "anthropic-version"), "2026-10-21")
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
        XCTAssertEqual(body["model"] as? String, "claude-opus-5-5")
        XCTAssertEqual(body["fallbacks"] as? String, "default")
        XCTAssertNil(body["thinking"])
        XCTAssertNil(body["temperature"])
        let outputConfig = try XCTUnwrap(body["output_config"] as? [String: Any])
        XCTAssertEqual(outputConfig["effort"] as? String, "high")
        XCTAssertEqual((outputConfig["format"] as? [String: Any])?["type"] as? String, "json_schema")
    }

    func testPKCEChallengeMatchesRFC7636Example() {
        // RFC 7636 Appendix B.
        XCTAssertEqual(
            PKCE.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
        )
        let pkce = PKCE()
        XCTAssertEqual(pkce.verifier.count, 64)
        XCTAssertEqual(pkce.challenge, PKCE.challenge(for: pkce.verifier))
    }

    func testLoopbackRequestTargetParsing() {
        XCTAssertEqual(
            OAuthLoopbackServer.requestTarget(from: "GET /callback?code=abc&state=xyz HTTP/1.1\r\nHost: localhost\r\n\r\n"),
            "/callback?code=abc&state=xyz"
        )
        XCTAssertNil(OAuthLoopbackServer.requestTarget(from: "POST /callback HTTP/1.1\r\n"))
    }

    func testFormEncoding() {
        let body = String(decoding: LinearOAuth.formEncode(["redirect_uri": "http://localhost:53682/callback", "a": "b c"]), as: UTF8.self)
        XCTAssertEqual(body, "a=b%20c&redirect_uri=http%3A%2F%2Flocalhost%3A53682%2Fcallback")
    }

    func testIssueDedupeKeepsFirst() {
        let deduped = LinearService.dedupe(issues + [issues[0]])
        XCTAssertEqual(deduped.map(\.id), ["id-1", "id-2"])
    }

    // MARK: - Tasks

    func testTasksAreMappedCleanedAndCapped() throws {
        let longQuote = String(repeating: "a", count: 260)
        let json = """
        {
          "summary": "s", "decisions": [], "taskContexts": [], "newTaskSuggestions": [],
          "tasks": [
            {"title": " Ödeme hatasını düzelt ", "category": "bug", "owner": "Sara", "linearIssueIdentifier": "hrp-1",
             "quote": {"speaker": "Sara", "text": "\(longQuote)", "timestamp": "[01:02]"}},
            {"title": "ödeme hatasını düzelt!", "category": "bug", "owner": null, "linearIssueIdentifier": null, "quote": null},
            {"title": "Rakip analizi", "category": "nonsense", "owner": " ", "linearIssueIdentifier": "XYZ-1", "quote": null},
            {"title": "Ali'yi ara", "category": "follow_up", "owner": null, "linearIssueIdentifier": null, "quote": null},
            {"title": "   ", "category": "other", "owner": null, "linearIssueIdentifier": null, "quote": null}
          ]
        }
        """
        let analysis = try TaskContextExtractor.makeAnalysis(from: Data(json.utf8), issues: issues, generatedBy: "t")
        let tasks = try XCTUnwrap(analysis.tasks)
        XCTAssertEqual(tasks.map(\.title), ["Ödeme hatasını düzelt", "Rakip analizi", "Ali'yi ara"])
        XCTAssertEqual(tasks.map(\.category), [.bug, .other, .followUp])
        XCTAssertEqual(tasks[0].linearIssueIdentifier, "HRP-1")
        XCTAssertEqual(tasks[0].linearIssueURL, "https://linear.app/i/HRP-1")
        XCTAssertEqual(tasks[0].quote?.text.count, TaskContextExtractor.maxQuoteLength)
        XCTAssertEqual(tasks[0].quote?.timestamp, "01:02")
        XCTAssertNil(tasks[1].linearIssueIdentifier, "invented identifiers are cleared, the task stays")
        XCTAssertNil(tasks[1].owner)
    }

    func testOutputWithoutTasksStillDecodes() throws {
        let json = #"{"summary": "s", "decisions": [], "taskContexts": [], "newTaskSuggestions": []}"#
        XCTAssertEqual(try TaskContextExtractor.makeAnalysis(from: Data(json.utf8), issues: issues, generatedBy: "t").tasks, [])
    }

    func testTaskSchemaIsStrict() throws {
        let final = try XCTUnwrap(AnalysisSchemas.finalAnalysis["properties"] as? [String: Any])
        let chunk = try XCTUnwrap(AnalysisSchemas.chunkNotes["properties"] as? [String: Any])
        XCTAssertNotNil(final["tasks"])
        XCTAssertNotNil(chunk["tasks"])
        let category = try XCTUnwrap((AnalysisSchemas.task["properties"] as? [String: Any])?["category"] as? [String: Any])
        XCTAssertEqual(category["enum"] as? [String], ["bug", "feature", "research", "follow_up", "meeting", "other"])
    }

    func testPreviousTaskTitlesReachThePrompt() {
        let session = MeetingSession(title: "T", startedAt: Date(), mode: .room)
        let prompt = AnalysisPrompts.singlePass(session: session, issues: [], transcript: "x", names: .default,
                                                previousTaskTitles: ["Ödeme hatasını düzelt"])
        XCTAssertTrue(prompt.contains("<previous_task_titles>\n- Ödeme hatasını düzelt\n</previous_task_titles>"))
        XCTAssertFalse(AnalysisPrompts.singlePass(session: session, issues: [], transcript: "x", names: .default).contains("previous_task_titles"))
    }

    func testLegacyAnalysisHasNoTasks() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let legacy = try decoder.decode(MeetingSession.self, from: Data(LegacySessionFixture.json.utf8))
        XCTAssertNotNil(legacy.analysis)
        XCTAssertNil(legacy.analysis?.tasks)
    }
}
