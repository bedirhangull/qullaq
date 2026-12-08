import XCTest
@testable import Qullaq

/// LinearStub only: nothing is written to a real Linear workspace.
@MainActor
final class LinearTaskSenderTests: XCTestCase {
    private func task(_ title: String, category: TaskCategory = .bug, owner: String? = nil, matched: String? = nil) -> MeetingTask {
        var task = MeetingTask(title: title, category: category, owner: owner, quote: Quote(speaker: "Sara", text: "Bunu bu hafta çözelim", timestamp: nil))
        task.linearIssueIdentifier = matched
        task.linearIssueURL = matched.map { "https://linear.app/t/issue/\($0)" }
        return task
    }

    private func session(_ tasks: [MeetingTask], contexts: [TaskContext] = []) -> MeetingSession {
        var session = MeetingSession(title: "Haftalık", startedAt: Date(timeIntervalSince1970: 1_780_000_000), mode: .meeting)
        session.analysis = MeetingAnalysis(summary: "", decisions: [], taskContexts: contexts, newTaskSuggestions: [], tasks: tasks, generatedAt: Date(), generatedBy: "test")
        return session
    }

    private func reply(_ request: LinearStub.Recorded) -> [String: Any] {
        if request.query.contains("QullaqTeamDirectory") { return LinearFixtures.teamDirectory }
        if request.query.contains("issueCreate") { return LinearFixtures.created("ENG-\(LinearStub.requests.count)") }
        if request.query.contains("commentCreate") { return LinearFixtures.comment("c-1") }
        if request.query.contains("issue(id") { return LinearFixtures.issue(request.variables["id"] as? String ?? "") }
        return ["errors": [["message": "unexpected"]]]
    }

    private func run(_ tasks: [MeetingTask], in session: MeetingSession, teamID: String? = "team-1") async -> (sent: [String: LinearTaskSender.Outcome], failed: [String]) {
        var sent: [String: LinearTaskSender.Outcome] = [:]
        var failed: [String] = []
        let sender = LinearTaskSender(client: LinearStub.client(), teamID: teamID, viewerID: "u-me", myNames: ["Yiğit"])
        await sender.send(tasks, session: session) { _ in } onSent: { sent[$0] = $1 } onFailed: { title, _ in failed.append(title) }
        return (sent, failed)
    }

    func testUnmatchedTaskBecomesIssueWithExactAssigneeAndCategoryLabel() async throws {
        LinearStub.install(reply)
        let tasks = [task("Ödeme ekranı çöküyor", category: .bug, owner: "Sara Yılmaz")]
        let result = await run(tasks, in: session(tasks))
        guard case .issue(let issue)? = result.sent["Ödeme ekranı çöküyor"] else { return XCTFail("no issue") }
        XCTAssertTrue(issue.identifier.hasPrefix("ENG-"))
        let create = try XCTUnwrap(LinearStub.requests.first { $0.query.contains("issueCreate") })
        XCTAssertEqual(create.variables["teamId"] as? String, "team-1")
        XCTAssertEqual(create.variables["title"] as? String, "Ödeme ekranı çöküyor")
        XCTAssertEqual(create.variables["assigneeId"] as? String, "u-sara")
        XCTAssertEqual(create.variables["labelIds"] as? [String], ["l-bug"])
        let description = try XCTUnwrap(create.variables["description"] as? String)
        XCTAssertTrue(description.contains("Haftalık"))
        XCTAssertTrue(description.hasSuffix("_qullaq ile oluşturuldu._"))
    }

    func testUnknownOwnerAndCategoryLeaveAssigneeAndLabelEmpty() async throws {
        LinearStub.install(reply)
        let tasks = [task("Toplantı notlarını paylaş", category: .followUp, owner: "Mehmet")]
        _ = await run(tasks, in: session(tasks))
        let create = try XCTUnwrap(LinearStub.requests.first { $0.query.contains("issueCreate") })
        XCTAssertNil(create.variables["assigneeId"])
        XCTAssertNil(create.variables["labelIds"])
    }

    func testMatchedTaskIsACommentOnTheExistingIssueAndNeverANewIssue() async throws {
        LinearStub.install(reply)
        let context = TaskContext(issueId: "uuid-684", issueIdentifier: "HRP-684", issueTitle: "", issueURL: nil, relevance: .high,
                                  summary: "", decisions: [], requirements: [], openQuestions: [], actionItems: [], quotes: [])
        let tasks = [task("Ödeme hatası", matched: "HRP-684"), task("Rapor", matched: "HRP-9")]
        let result = await run(tasks, in: session(tasks, contexts: [context]), teamID: nil)
        XCTAssertEqual(result.sent.count, 2)
        XCTAssertFalse(LinearStub.requests.contains { $0.query.contains("issueCreate") })
        let comments = LinearStub.requests.filter { $0.query.contains("commentCreate") }
        XCTAssertEqual(comments.map { $0.variables["issueId"] as? String }, ["uuid-684", "id-HRP-9"], "known id from the analysis, else looked up")
        let body = try XCTUnwrap(comments.first?.variables["body"] as? String)
        XCTAssertTrue(body.contains("Ödeme hatası"))
        XCTAssertTrue(body.contains("Bunu bu hafta çözelim"))
    }

    func testAlreadySentTasksAreSkipped() async {
        LinearStub.install(reply)
        var done = task("Gönderildi")
        done.linearIssueID = "id-ENG-1"
        var commented = task("Yorumlandı", matched: "HRP-1")
        commented.linearCommentID = "c-0"
        let result = await run([done, commented], in: session([done, commented]))
        XCTAssertTrue(result.sent.isEmpty)
        XCTAssertTrue(LinearStub.requests.isEmpty)
        XCTAssertEqual(LinearTaskSender.pending([done, commented, task("Yeni")], titles: ["Gönderildi", "Yeni"]).map(\.title), ["Yeni"])
    }

    func testOneFailureDoesNotStopTheRest() async {
        LinearStub.install { request in
            if request.query.contains("issueCreate"), (request.variables["title"] as? String) == "Kötü" {
                return ["errors": [["message": "boom"]]]
            }
            return self.reply(request)
        }
        let tasks = [task("Kötü"), task("İyi")]
        let result = await run(tasks, in: session(tasks))
        XCTAssertEqual(result.failed, ["Kötü"])
        XCTAssertNotNil(result.sent["İyi"])
    }

    func testDirectoryFailureStillCreatesTheIssueUnassigned() async throws {
        LinearStub.install { request in
            request.query.contains("QullaqTeamDirectory") ? ["errors": [["message": "nope"]]] : self.reply(request)
        }
        let tasks = [task("X", owner: "Sara Yılmaz")]
        let result = await run(tasks, in: session(tasks))
        XCTAssertNotNil(result.sent["X"])
        let create = try XCTUnwrap(LinearStub.requests.first { $0.query.contains("issueCreate") })
        XCTAssertNil(create.variables["assigneeId"])
    }

    func testNoTeamFailsOnlyUnmatchedTasks() async {
        LinearStub.install(reply)
        let tasks = [task("Yeni iş"), task("Eşleşen", matched: "HRP-2")]
        XCTAssertTrue(LinearTaskSender.needsTeam(tasks))
        XCTAssertFalse(LinearTaskSender.needsTeam([tasks[1]]))
        let result = await run(tasks, in: session(tasks), teamID: nil)
        XCTAssertEqual(result.failed, ["Yeni iş"])
        XCTAssertNotNil(result.sent["Eşleşen"])
    }

    // MARK: DEBUG dry run ("Linear kuru deneme")

    func testDryRunSendsNoMutationAndShowsWhatWouldBeWritten() async throws {
        LinearStub.install(reply)
        let context = TaskContext(issueId: "uuid-684", issueIdentifier: "HRP-684", issueTitle: "", issueURL: nil, relevance: .high,
                                  summary: "", decisions: [], requirements: [], openQuestions: [], actionItems: [], quotes: [])
        let tasks = [
            task("Ödeme ekranı çöküyor", category: .bug, owner: "Sara Yılmaz"),
            task("Notları paylaş", category: .followUp, owner: "Mehmet"),
            task("Ödeme hatası", matched: "HRP-684"),
            task("Rapor", matched: "HRP-9"),
        ]
        let sender = LinearTaskSender(client: LinearStub.client(), teamID: "team-1", viewerID: "u-me", myNames: ["Yiğit"])
        let report = await sender.dryRun(tasks, session: session(tasks, contexts: [context])) { _ in "Mühendislik (ENG)" }

        XCTAssertFalse(LinearStub.requests.contains { $0.query.lowercased().contains("mutation") }, "a dry run must not send a single mutation")
        XCTAssertFalse(LinearStub.requests.contains { $0.query.contains("issueCreate") || $0.query.contains("commentCreate") })
        XCTAssertEqual(LinearStub.requests.filter { $0.query.contains("QullaqTeamDirectory") }.count, 1)
        XCTAssertEqual(report.items.map(\.taskTitle), tasks.map(\.title))
        XCTAssertTrue(report.items.allSatisfy { $0.error == nil })

        let new = report.items[0]
        XCTAssertEqual(new.kind, .issue(teamName: "Mühendislik (ENG)"))
        XCTAssertEqual(new.title, "Ödeme ekranı çöküyor")
        XCTAssertEqual(new.assignee?.id, "u-sara")
        XCTAssertEqual(new.label?.id, "l-bug")
        XCTAssertEqual(new.body, LinearCommentFormatter.taskIssueDescription(for: tasks[0], session: session(tasks, contexts: [context])))

        let unmatched = report.items[1]
        XCTAssertEqual(unmatched.assignee, .noMember(owner: "Mehmet"))
        guard case .notFound? = unmatched.label else { return XCTFail("label should be missing") }

        XCTAssertEqual(report.items[2].kind, .comment(issueIdentifier: "HRP-684", issueID: "uuid-684"))
        XCTAssertEqual(report.items[3].kind, .comment(issueIdentifier: "HRP-9", issueID: "id-HRP-9"), "looked up with a read query")
        XCTAssertTrue(report.items[2].body?.contains("Bunu bu hafta çözelim") ?? false)
        XCTAssertEqual(report.logLines.count, 4)
        XCTAssertTrue(report.logLines[0].contains("assignee: Sara Yılmaz"))
    }

    func testReadOnlyClientRefusesMutationsBeforeTheNetwork() async {
        LinearStub.install(reply)
        var client = LinearStub.client()
        client.readOnly = true
        do {
            _ = try await client.createComment(issueId: "x", body: "y")
            XCTFail("should throw")
        } catch {}
        do {
            _ = try await client.createIssue(teamId: "t", title: "a", description: "b", assigneeId: nil, labelIds: [])
            XCTFail("should throw")
        } catch {}
        XCTAssertTrue(LinearStub.requests.isEmpty)
    }

    func testAssigneeReasons() {
        let members = [LinearMember(id: "u-1", name: "Ali Kaya", displayName: "ali", email: "ali@x.com", active: true),
                       LinearMember(id: "u-2", name: "Ali Kaya", displayName: "ali2", email: "ali2@x.com", active: true)]
        XCTAssertEqual(LinearTaskMatching.assignee(owner: nil, members: members, viewerID: nil, myNames: []), .noOwner)
        XCTAssertEqual(LinearTaskMatching.assignee(owner: "Ben", members: members, viewerID: "u-9", myNames: []), .meNotInTeam(owner: "Ben"))
        XCTAssertEqual(LinearTaskMatching.assignee(owner: "Ali Kaya", members: members, viewerID: nil, myNames: []), .ambiguous(owner: "Ali Kaya", count: 2))
        XCTAssertEqual(LinearTaskMatching.assignee(owner: "ali2", members: members, viewerID: nil, myNames: []), .matched(members[1]))
    }

    func testApplyStoresTheSendOnTheTask() {
        var issueTask = task("A")
        issueTask.apply(.issue(LinearCreatedIssue(id: "i1", identifier: "ENG-1", url: "https://l/ENG-1")))
        XCTAssertTrue(issueTask.isSentToLinear)
        XCTAssertEqual(issueTask.linearSentURL, "https://l/ENG-1")

        var commentTask = task("B", matched: "HRP-3")
        commentTask.apply(.comment(issueID: "x", LinearCreatedComment(id: "c", url: nil)))
        XCTAssertTrue(commentTask.isSentToLinear)
        XCTAssertEqual(commentTask.linearSentURL, "https://linear.app/t/issue/HRP-3")
    }
}

final class LinearTaskFormatterTests: XCTestCase {
    private let session = MeetingSession(title: "Sprint planlama", startedAt: Date(timeIntervalSince1970: 1_780_000_000), mode: .meeting)

    func testIssueDescriptionHasMeetingDateShortQuoteNotionAndFooter() {
        var task = MeetingTask(title: "İş", category: .feature, owner: nil, quote: Quote(speaker: "Ben", text: String(repeating: "a", count: 300), timestamp: nil))
        task.notionPageURL = "https://notion.so/page-1"
        let text = LinearCommentFormatter.taskIssueDescription(for: task, session: session)
        XCTAssertTrue(text.contains("**Toplantı:** Sprint planlama"))
        XCTAssertTrue(text.contains("**Tarih:**"))
        XCTAssertTrue(text.contains("(https://notion.so/page-1)"))
        XCTAssertTrue(text.hasSuffix("_qullaq ile oluşturuldu._"))
        let quote = text.split(separator: "\n").first { $0.hasPrefix(">") }.map(String.init) ?? ""
        XCTAssertTrue(quote.contains(String(repeating: "a", count: 199) + "…"))
        XCTAssertFalse(quote.contains(String(repeating: "a", count: 200)))
    }

    func testIssueDescriptionWithoutQuoteOrNotion() {
        let task = MeetingTask(title: "İş", category: .feature, owner: nil, quote: nil)
        let text = LinearCommentFormatter.taskIssueDescription(for: task, session: session)
        XCTAssertFalse(text.contains(">"))
        XCTAssertFalse(text.contains("Notion"))
    }

    func testTaskCommentHasMeetingTaskAndQuote() {
        let task = MeetingTask(title: "Ödeme hatası", category: .bug, owner: "Sara", quote: Quote(speaker: "Sara", text: "Hemen bakalım", timestamp: nil))
        let text = LinearCommentFormatter.taskComment(for: task, session: session)
        XCTAssertTrue(text.hasPrefix("### qullaq toplantı notu: Sprint planlama"))
        XCTAssertTrue(text.contains("**Görev:** Ödeme hatası"))
        XCTAssertTrue(text.contains("Sorumlu: Sara"))
        XCTAssertTrue(text.contains("> \"Hemen bakalım\" — Sara"))
    }
}
