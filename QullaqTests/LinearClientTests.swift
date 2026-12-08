import XCTest
@testable import Qullaq

/// Every call goes to LinearStub (URLProtocol); nothing reaches a real workspace.
final class LinearClientTests: XCTestCase {
    func testTeamDirectoryReadsMembersAndLabelsAndSkipsInactiveMembers() async throws {
        LinearStub.install { _ in LinearFixtures.teamDirectory }
        let directory = try await LinearStub.client().teamDirectory(teamId: "team-1")
        XCTAssertEqual(directory.teamId, "team-1")
        XCTAssertEqual(directory.members.map(\.id), ["u-me", "u-sara"])
        XCTAssertEqual(directory.labels.map(\.name), ["bug", "Feature", "Araştırma"])
        let request = try XCTUnwrap(LinearStub.requests.first)
        XCTAssertTrue(request.query.contains("QullaqTeamDirectory"))
        XCTAssertEqual(request.variables["teamId"] as? String, "team-1")
    }

    func testCreateIssueSendsAssigneeAndLabelsOnlyWhenKnown() async throws {
        LinearStub.install { _ in LinearFixtures.created("ENG-7") }
        let client = LinearStub.client()
        let issue = try await client.createIssue(teamId: "team-1", title: "Ödeme ekranı", description: "Açıklama", assigneeId: "u-sara", labelIds: ["l-bug"])
        XCTAssertEqual(issue, LinearCreatedIssue(id: "id-ENG-7", identifier: "ENG-7", url: "https://linear.app/t/issue/ENG-7"))
        let full = try XCTUnwrap(LinearStub.requests.last)
        XCTAssertEqual(full.variables["assigneeId"] as? String, "u-sara")
        XCTAssertEqual(full.variables["labelIds"] as? [String], ["l-bug"])

        _ = try await client.createIssue(teamId: "team-1", title: "Başka", description: "", assigneeId: nil, labelIds: [])
        let bare = try XCTUnwrap(LinearStub.requests.last)
        XCTAssertNil(bare.variables["assigneeId"])
        XCTAssertNil(bare.variables["labelIds"])
    }

    func testCreateCommentReturnsItsID() async throws {
        LinearStub.install { _ in LinearFixtures.comment("c-1") }
        let comment = try await LinearStub.client().createComment(issueId: "id-HRP-684", body: "Not")
        XCTAssertEqual(comment.id, "c-1")
        XCTAssertEqual(LinearStub.requests.first?.variables["issueId"] as? String, "id-HRP-684")
    }

    func testIssueLookupByIdentifier() async throws {
        LinearStub.install { _ in LinearFixtures.issue("HRP-684") }
        let reference = try await LinearStub.client().issueReference(identifier: "HRP-684")
        XCTAssertEqual(reference.id, "id-HRP-684")
    }

    func testFailedCreateThrows() async {
        LinearStub.install { _ in ["data": ["issueCreate": ["success": false]]] }
        do {
            _ = try await LinearStub.client().createIssue(teamId: "t", title: "x", description: "", assigneeId: nil, labelIds: [])
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? LinearError, .graphQL("Görev oluşturulamadı."))
        }
    }
}

final class LinearTaskMatchingTests: XCTestCase {
    private let members = [
        LinearMember(id: "u-me", name: "Yiğit Önay", displayName: "yigit", email: "yigit@example.com"),
        LinearMember(id: "u-sara", name: "Sara Yılmaz", displayName: "sara", email: "sara@example.com"),
        LinearMember(id: "u-ali1", name: "Ali", displayName: "ali.k", email: "ali.k@example.com"),
        LinearMember(id: "u-ali2", name: "Ali", displayName: "ali.d", email: "ali.d@example.com"),
    ]

    func testExactNameDisplayNameOrEmailMatches() {
        XCTAssertEqual(LinearTaskMatching.assigneeID(owner: "Sara Yılmaz", members: members, viewerID: "u-me", myNames: []), "u-sara")
        XCTAssertEqual(LinearTaskMatching.assigneeID(owner: "  SARA  ", members: members, viewerID: "u-me", myNames: []), "u-sara")
        XCTAssertEqual(LinearTaskMatching.assigneeID(owner: "sara@example.com", members: members, viewerID: "u-me", myNames: []), "u-sara")
    }

    func testNoGuessing() {
        XCTAssertNil(LinearTaskMatching.assigneeID(owner: "Sara Y.", members: members, viewerID: "u-me", myNames: []), "partial name")
        XCTAssertNil(LinearTaskMatching.assigneeID(owner: "Ali", members: members, viewerID: "u-me", myNames: []), "two members named Ali")
        XCTAssertNil(LinearTaskMatching.assigneeID(owner: nil, members: members, viewerID: "u-me", myNames: []))
        XCTAssertNil(LinearTaskMatching.assigneeID(owner: "", members: members, viewerID: "u-me", myNames: []))
    }

    func testBenIsTheConnectedUserWhenInTheTeam() {
        XCTAssertEqual(LinearTaskMatching.assigneeID(owner: "Ben", members: members, viewerID: "u-me", myNames: ["Yiğit"]), "u-me")
        XCTAssertEqual(LinearTaskMatching.assigneeID(owner: "yiğit", members: members, viewerID: "u-me", myNames: ["Yiğit"]), "u-me")
        XCTAssertNil(LinearTaskMatching.assigneeID(owner: "Ben", members: members, viewerID: "u-outside", myNames: []), "viewer not in the team")
    }

    func testLabelMatchesTheCategoryNameOnly() {
        let labels = [LinearLabel(id: "l-bug", name: "BUG"), LinearLabel(id: "l-r", name: "araştırma"), LinearLabel(id: "l-x", name: "Bugfix")]
        XCTAssertEqual(LinearTaskMatching.labelID(for: .bug, labels: labels), "l-bug")
        XCTAssertEqual(LinearTaskMatching.labelID(for: .research, labels: labels), "l-r")
        XCTAssertNil(LinearTaskMatching.labelID(for: .feature, labels: labels), "no label is created or guessed")
    }
}

final class MeetingTaskLinearFieldsTests: XCTestCase {
    /// A task as v0.2 wrote it, before the Linear fields: still decodes, nothing marked sent.
    func testTaskWithoutLinearFieldsDecodes() throws {
        let json = #"{"title":"Ödeme ekranı","category":"bug","owner":"Sara","notionPageID":"p-1"}"#
        let task = try JSONDecoder().decode(MeetingTask.self, from: Data(json.utf8))
        XCTAssertNil(task.linearIssueID)
        XCTAssertNil(task.linearCommentID)
        XCTAssertFalse(task.isSentToLinear)
        XCTAssertEqual(task.notionPageID, "p-1")
    }

    func testLegacySessionStillLoads() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let session = try decoder.decode(MeetingSession.self, from: Data(LegacySessionFixture.json.utf8))
        XCTAssertEqual(session.id, LegacySessionFixture.id)
        XCTAssertNil(session.analysis?.tasks)
    }
}
