//
//  NotionTaskSyncTests.swift
//  QullaqTests
//
//  The send flow against a stub Notion: schema top-up, lookup by key, create only when missing.
//

import XCTest
@testable import Qullaq

final class NotionTaskSyncTests: XCTestCase {
    typealias Reply = NotionStub.Reply

    private let session = MeetingSession(
        id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
        title: "Sprint planning",
        startedAt: Date(timeIntervalSince1970: 1_796_000_000),
        mode: .room
    )

    private func task(_ title: String, page: String? = nil) -> MeetingTask {
        MeetingTask(
            title: title, category: .bug, owner: "Sara",
            quote: Quote(speaker: "Sara", text: String(repeating: "ç", count: 250), timestamp: "01:02"),
            linearIssueIdentifier: "HRP-1", linearIssueURL: "https://linear.app/i/HRP-1",
            notionPageID: page
        )
    }

    /// A Notion with the given schema where `existingKeys` already have pages.
    private func installNotion(properties: [String: [String: Any]] = NotionFixtures.completeProperties, existingKeys: Set<String> = []) {
        NotionStub.install { request in
            switch (request.method, request.path) {
            case ("GET", "/v1/databases/\(NotionFixtures.databaseID)"):
                return Reply(status: 200, body: NotionFixtures.database)
            case ("GET", "/v1/data_sources/ds-1"):
                return Reply(status: 200, body: NotionFixtures.dataSource(properties))
            case ("PATCH", "/v1/data_sources/ds-1"):
                return Reply(status: 200, body: NotionFixtures.dataSource(NotionFixtures.completeProperties))
            case ("POST", "/v1/data_sources/ds-1/query"):
                let filter = request.body?["filter"] as? [String: Any]
                let key = (filter?["rich_text"] as? [String: Any])?["equals"] as? String ?? ""
                return Reply(status: 200, body: ["results": existingKeys.contains(key) ? [NotionFixtures.page("old-page")] : []])
            case ("POST", "/v1/pages"):
                return Reply(status: 200, body: NotionFixtures.page("new-\(NotionStub.requests.count)"))
            default:
                return Reply(status: 404, body: ["code": "object_not_found", "message": request.path])
            }
        }
    }

    private func sync() -> NotionTaskSync {
        NotionTaskSync(client: NotionStub.client(), databaseID: NotionFixtures.databaseID)
    }

    @MainActor
    func testCreatesMissingPagesAndReusesExistingOnes() async throws {
        let existing = NotionTaskSync.key(sessionID: session.id, title: "Ödeme hatasını düzelt")
        installNotion(existingKeys: [existing])
        var recorded: [String: String] = [:]
        let created = try await sync().send([task("Ödeme hatasını düzelt"), task("Rakip analizi")], session: session) { title, page in
            recorded[title] = page.id
        }
        XCTAssertEqual(created, 1)
        XCTAssertEqual(recorded["Ödeme hatasını düzelt"], "old-page", "a page with the same key is reused, not duplicated")
        XCTAssertNotNil(recorded["Rakip analizi"])
        let methods = NotionStub.requests.map { "\($0.method) \($0.path)" }
        XCTAssertEqual(methods.filter { $0 == "POST /v1/pages" }.count, 1)
        XCTAssertFalse(methods.contains("PATCH /v1/data_sources/ds-1"), "complete schema is left alone")
    }

    @MainActor
    func testAlreadySentTasksMakeNoRequests() async throws {
        installNotion()
        let created = try await sync().send([task("Gönderilmiş", page: "p-1")], session: session) { _, _ in }
        XCTAssertEqual(created, 0)
        XCTAssertTrue(NotionStub.requests.isEmpty)
    }

    @MainActor
    func testMissingPropertiesAreAddedBeforeWriting() async throws {
        var properties = NotionFixtures.completeProperties
        properties["Qullaq Key"] = nil
        properties["Alıntı"] = nil
        installNotion(properties: properties)
        _ = try await sync().send([task("Yeni iş")], session: session) { _, _ in }
        let patch = try XCTUnwrap(NotionStub.requests.first { $0.method == "PATCH" }?.body?["properties"] as? [String: Any])
        XCTAssertEqual(Set(patch.keys), ["Qullaq Key", "Alıntı"])
        let order = NotionStub.requests.map(\.method)
        XCTAssertLessThan(order.firstIndex(of: "PATCH")!, order.lastIndex(of: "POST")!)
    }

    @MainActor
    func testTypeConflictStopsBeforeAnyWrite() async {
        var properties = NotionFixtures.completeProperties
        properties["Sahip"] = ["type": "people", "people": [String: Any]()]
        installNotion(properties: properties)
        do {
            _ = try await sync().send([task("İş")], session: session) { _, _ in }
            XCTFail("expected a conflict")
        } catch {
            guard case .schemaConflict(let conflicts)? = error as? NotionError else { return XCTFail("\(error)") }
            XCTAssertTrue(conflicts[0].contains("Sahip"))
        }
        XCTAssertFalse(NotionStub.requests.contains { $0.method != "GET" }, "no PATCH, query or create")
    }

    @MainActor
    func testPagePropertiesShape() throws {
        installNotion()
        let key = NotionTaskSync.key(sessionID: session.id, title: "Ödeme Hatasını Düzelt!")
        XCTAssertEqual(key, "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee:odeme hatasini duzelt")

        let properties = NotionTaskSync.properties(
            for: task("Ödeme hatasını düzelt"), session: session, key: key, titleProperty: "Name",
            names: ["Kategori": "kategori"]
        )
        func plain(_ name: String, _ type: String) -> String? {
            ((properties[name] as? [String: Any])?[type] as? [[String: Any]])?.first.flatMap { ($0["text"] as? [String: Any])?["content"] as? String }
        }
        XCTAssertEqual(plain("Name", "title"), "Ödeme hatasını düzelt")
        XCTAssertEqual(((properties["kategori"] as? [String: Any])?["select"] as? [String: String])?["name"], "Bug", "uses the database's own property name")
        XCTAssertEqual(((properties["Durum"] as? [String: Any])?["select"] as? [String: String])?["name"], "Yapılacak")
        XCTAssertEqual(plain("Sahip", "rich_text"), "Sara")
        XCTAssertEqual(plain("Toplantı", "rich_text"), "Sprint planning")
        XCTAssertEqual(plain("Qullaq Key", "rich_text"), key)
        XCTAssertEqual(plain("Alıntı", "rich_text")?.count, NotionProperty.quoteLimit)
        XCTAssertEqual((properties["Linear"] as? [String: String])?["url"], "https://linear.app/i/HRP-1")
        let start = ((properties["Tarih"] as? [String: Any])?["date"] as? [String: String])?["start"]
        XCTAssertEqual(start, NotionTaskSync.isoDate(session.startedAt))
    }

    func testIsoDateKeepsTheOffset() {
        let istanbul = TimeZone(identifier: "Europe/Istanbul")!
        XCTAssertEqual(NotionTaskSync.isoDate(Date(timeIntervalSince1970: 0), timeZone: istanbul), "1970-01-01T02:00:00+02:00")
    }

    func testEmptyOwnerAndNoLinearAreOmittedCleanly() {
        var bare = task("Ali'yi ara")
        bare.owner = nil
        bare.quote = nil
        bare.linearIssueURL = nil
        let properties = NotionTaskSync.properties(for: bare, session: session, key: "k", titleProperty: "Name")
        XCTAssertEqual((properties["Sahip"] as? [String: Any])?["rich_text"] as? [[String: Any]] as? NSArray, [])
        XCTAssertNil(properties["Linear"])
    }

    // MARK: Reanalysis carry-over

    func testReanalysisKeepsNotionPagesAndDoesNotResend() {
        var sent = task("Ödeme hatasını düzelt", page: "p-1")
        sent.notionPageURL = "https://www.notion.so/p1"
        let gone = task("Eski iş", page: "p-2")
        let old = MeetingAnalysis(summary: "", decisions: [], taskContexts: [], newTaskSuggestions: [],
                                  tasks: [sent, gone], generatedAt: Date(), generatedBy: "t")
        let new = MeetingAnalysis(summary: "", decisions: [], taskContexts: [], newTaskSuggestions: [],
                                  tasks: [task("ödeme hatasını düzelt"), task("Yepyeni iş")], generatedAt: Date(), generatedBy: "t")

        let merged = AnalysisCarryOver.apply(old: old, to: new)
        let tasks = merged.tasks ?? []
        XCTAssertEqual(tasks.map(\.title), ["ödeme hatasını düzelt", "Yepyeni iş", "Eski iş"])
        XCTAssertEqual(tasks.map(\.notionPageID), ["p-1", nil, "p-2"])
        XCTAssertEqual(tasks[0].notionPageURL, "https://www.notion.so/p1")
        XCTAssertEqual(tasks.filter { $0.notionPageID == nil }.count, 1, "only the new task is left to send")
    }

    func testSameTitleGivesSameKeyAcrossReanalysis() {
        XCTAssertEqual(
            NotionTaskSync.key(sessionID: session.id, title: "Ödeme hatasını düzelt"),
            NotionTaskSync.key(sessionID: session.id, title: "  ödeme HATASINI düzelt. ")
        )
        XCTAssertNotEqual(
            NotionTaskSync.key(sessionID: session.id, title: "Ödeme hatasını düzelt"),
            NotionTaskSync.key(sessionID: UUID(), title: "Ödeme hatasını düzelt")
        )
    }
}
