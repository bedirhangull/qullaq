//
//  NotionClientTests.swift
//  QullaqTests
//
//  Request shapes, retries and error mapping against a URLProtocol stub (no network).
//

import XCTest
@testable import Qullaq

final class NotionClientTests: XCTestCase {
    typealias Reply = NotionStub.Reply

    // MARK: Basics

    func testVersionIsTheVerifiedOne() {
        XCTAssertEqual(NotionAPI.version, "2026-12-01")
    }

    func testHeadersAndDatabaseLookup() async throws {
        NotionStub.install { _ in Reply(status: 200, body: NotionFixtures.database) }
        let database = try await NotionStub.client().retrieveDatabase(id: NotionFixtures.databaseID)
        XCTAssertEqual(database.dataSourceID, NotionFixtures.dataSourceID)
        XCTAssertEqual(database.title, "Toplantı görevleri")

        let request = try XCTUnwrap(NotionStub.requests.first)
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.path, "/v1/databases/\(NotionFixtures.databaseID)")
        XCTAssertEqual(request.headers["Authorization"], "Bearer ntn_test_token_1234")
        XCTAssertEqual(request.headers["Notion-Version"], NotionAPI.version)
    }

    func testDatabaseWithoutDataSourceFails() async {
        NotionStub.install { _ in Reply(status: 200, body: ["id": "x", "data_sources": [Any]()]) }
        do {
            _ = try await NotionStub.client().retrieveDatabase(id: "x")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? NotionError, .noDataSource)
        }
    }

    func testQueryUsesRichTextEqualsFilter() async throws {
        NotionStub.install { _ in Reply(status: 200, body: ["results": [NotionFixtures.page("p-1")]]) }
        let pages = try await NotionStub.client().queryPages(dataSourceID: "ds-1", property: "Qullaq Key", equals: "abc")
        XCTAssertEqual(pages, [NotionPageRef(id: "p-1", url: "https://www.notion.so/p-1")])

        let request = try XCTUnwrap(NotionStub.requests.first)
        XCTAssertEqual(request.method, "POST")
        XCTAssertEqual(request.path, "/v1/data_sources/ds-1/query")
        let filter = try XCTUnwrap(request.body?["filter"] as? [String: Any])
        XCTAssertEqual(filter["property"] as? String, "Qullaq Key")
        XCTAssertEqual((filter["rich_text"] as? [String: Any])?["equals"] as? String, "abc")
        XCTAssertEqual(request.body?["page_size"] as? Int, 5)
    }

    func testCreatePageUsesDataSourceParent() async throws {
        NotionStub.install { _ in Reply(status: 200, body: NotionFixtures.page("p-9")) }
        let page = try await NotionStub.client().createPage(dataSourceID: "ds-1", properties: ["Name": ["title": [Any]()]])
        XCTAssertEqual(page.id, "p-9")
        let request = try XCTUnwrap(NotionStub.requests.first)
        XCTAssertEqual(request.path, "/v1/pages")
        let parent = try XCTUnwrap(request.body?["parent"] as? [String: String])
        XCTAssertEqual(parent, ["type": "data_source_id", "data_source_id": "ds-1"])
    }

    // MARK: Retries

    func testRateLimitWaitsRetryAfterThenSucceeds() async throws {
        var calls = 0
        NotionStub.install { _ in
            calls += 1
            if calls == 1 {
                return Reply(status: 429, body: ["code": "rate_limited", "message": "slow down"], headers: ["Retry-After": "7"])
            }
            return Reply(status: 200, body: NotionFixtures.page("p-1"))
        }
        let sleeps = NotionStub.SleepLog()
        _ = try await NotionStub.client(sleeps: sleeps).createPage(dataSourceID: "ds-1", properties: [:])
        XCTAssertEqual(sleeps.all, [7])
        XCTAssertEqual(NotionStub.requests.count, 2, "429 means nothing was written, so even a create is retried")
    }

    func testBlockedRequestIsNotRetried() async {
        NotionStub.install { _ in
            Reply(status: 429, body: ["code": "rate_limited", "message": "", "additional_data": ["rate_limit_reason": "public_api_request_blocked"]])
        }
        _ = try? await NotionStub.client().queryPages(dataSourceID: "ds", property: "k", equals: "v")
        XCTAssertEqual(NotionStub.requests.count, 1)
    }

    func testServerErrorOnCreateIsNotRepeated() async {
        NotionStub.install { _ in Reply(status: 502, body: ["code": "bad_gateway", "message": ""]) }
        do {
            _ = try await NotionStub.client().createPage(dataSourceID: "ds-1", properties: [:])
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual((error as? NotionError)?.isRetryable, true)
        }
        XCTAssertEqual(NotionStub.requests.count, 1, "a write that may have landed must not be sent twice")
    }

    func testServerErrorOnQueryIsRetried() async throws {
        var calls = 0
        NotionStub.install { _ in
            calls += 1
            return calls < 3 ? Reply(status: 503, body: ["code": "service_unavailable", "message": ""]) : Reply(status: 200, body: ["results": [Any]()])
        }
        let sleeps = NotionStub.SleepLog()
        let pages = try await NotionStub.client(sleeps: sleeps).queryPages(dataSourceID: "ds", property: "k", equals: "v")
        XCTAssertTrue(pages.isEmpty)
        XCTAssertEqual(sleeps.all, [1, 2], "exponential backoff without Retry-After")
    }

    func testCommittedCreateAfter503ReturnsThePage() async throws {
        NotionStub.install { _ in
            Reply(status: 503, body: [
                "code": "service_unavailable", "message": "timeout",
                "additional_data": ["committed_resource_id": "1234abcd-0000-0000-0000-000000000000"],
            ])
        }
        let page = try await NotionStub.client().createPage(dataSourceID: "ds-1", properties: [:])
        XCTAssertEqual(page.id, "1234abcd-0000-0000-0000-000000000000")
        XCTAssertEqual(page.url, "https://www.notion.so/1234abcd000000000000000000000000")
        XCTAssertEqual(NotionStub.requests.count, 1)
    }

    func testErrorMessagesAreTurkishAndSpecific() async {
        NotionStub.install { _ in Reply(status: 404, body: ["code": "object_not_found", "message": "Could not find database"]) }
        do {
            _ = try await NotionStub.client().retrieveDatabase(id: "x")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? NotionError, .http(status: 404, code: "object_not_found", message: "Could not find database"))
            XCTAssertTrue(error.localizedDescription.contains("Connections"))
        }
    }

    // MARK: Helpers

    func testDatabaseIDFromURLOrID() {
        let dashed = "1f2e3d4c-5b6a-4987-a654-3210fedcba98"
        XCTAssertEqual(NotionAPI.databaseID(from: "1f2e3d4c5b6a4987a6543210fedcba98"), dashed)
        XCTAssertEqual(NotionAPI.databaseID(from: " \(dashed) "), dashed)
        XCTAssertEqual(NotionAPI.databaseID(from: "https://www.notion.so/acme/Gorevler-1f2e3d4c5b6a4987a6543210fedcba98?v=aaaabbbbccccddddeeeeffff00001111"), dashed)
        XCTAssertNil(NotionAPI.databaseID(from: "https://www.notion.so/acme/Gorevler"))
    }

    func testTokenIsMasked() {
        XCTAssertEqual(NotionAPI.masked("ntn_1234567890abcdef"), "ntn_••••cdef")
        XCTAssertFalse(NotionAPI.masked("ntn_1234567890abcdef").contains("567890"))
    }

    // MARK: Schema plan

    func testCompleteDatabaseNeedsNothing() throws {
        let source = try NotionClient.dataSource(from: NotionFixtures.dataSource(NotionFixtures.completeProperties))
        let plan = NotionSchemaPlan.make(for: source)
        XCTAssertEqual(plan.titleProperty, "Name")
        XCTAssertFalse(plan.needsUpdate)
        XCTAssertTrue(plan.conflicts.isEmpty)
    }

    func testMissingPropertiesAndOptionsArePatchedKeepingExistingOptions() throws {
        var properties = NotionFixtures.completeProperties
        properties["Sahip"] = nil
        properties["Linear"] = nil
        properties["Kategori"] = NotionFixtures.select([("c-bug", "bug"), ("c-x", "Önemli")])
        let source = try NotionClient.dataSource(from: NotionFixtures.dataSource(properties))
        let plan = NotionSchemaPlan.make(for: source)
        XCTAssertEqual(Set(plan.missingProperties), ["Sahip", "Linear"])
        XCTAssertEqual(plan.missingOptions["Kategori"], ["Feature", "Araştırma", "Takip", "Toplantı", "Diğer"], "\"bug\" matches \"Bug\"")

        let patch = plan.patch(for: source)
        XCTAssertNotNil((patch["Sahip"] as? [String: Any])?["rich_text"])
        XCTAssertNotNil((patch["Linear"] as? [String: Any])?["url"])
        let options = try XCTUnwrap(((patch["Kategori"] as? [String: Any])?["select"] as? [String: Any])?["options"] as? [[String: String]])
        XCTAssertEqual(Array(options.prefix(2)), [["id": "c-bug"], ["id": "c-x"]], "existing options are sent back or Notion removes them")
        XCTAssertEqual(options.count, 7)
        XCTAssertNil(patch["Durum"])
    }

    func testTypeConflictIsReportedNotPatched() throws {
        var properties = NotionFixtures.completeProperties
        properties["Durum"] = ["type": "status", "status": ["options": [["id": "1", "name": "Yapılacak"]]]]
        let source = try NotionClient.dataSource(from: NotionFixtures.dataSource(properties))
        let plan = NotionSchemaPlan.make(for: source)
        XCTAssertEqual(plan.conflicts.count, 1)
        XCTAssertTrue(plan.conflicts[0].contains("Durum"))
        XCTAssertNil(plan.patch(for: source)["Durum"])
    }
}
