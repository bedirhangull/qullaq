//
//  NotionStub.swift
//  QullaqTests
//
//  URLProtocol stub: Notion tests never reach api.notion.com.
//

import Foundation
@testable import Qullaq

final class NotionStub: URLProtocol {
    struct Reply {
        var status: Int
        var body: [String: Any]
        var headers: [String: String] = [:]
    }

    struct Recorded {
        var method: String
        var path: String
        var headers: [String: String]
        var body: [String: Any]?
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handler: ((Recorded) -> Reply)?
    nonisolated(unsafe) private static var recorded: [Recorded] = []

    static func install(_ handler: @escaping (Recorded) -> Reply) {
        lock.lock(); defer { lock.unlock() }
        self.handler = handler
        recorded = []
    }

    static var requests: [Recorded] {
        lock.lock(); defer { lock.unlock() }
        return recorded
    }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NotionStub.self]
        return URLSession(configuration: configuration)
    }

    static func client(maxRetries: Int = 3, sleeps: SleepLog = SleepLog()) -> NotionClient {
        NotionClient(token: "ntn_test_token_1234", session: session(), maxRetries: maxRetries) { seconds in
            sleeps.append(seconds)
        }
    }

    final class SleepLog: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [TimeInterval] = []
        func append(_ value: TimeInterval) { lock.lock(); values.append(value); lock.unlock() }
        var all: [TimeInterval] { lock.lock(); defer { lock.unlock() }; return values }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var bodyData = request.httpBody
        if bodyData == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            stream.close()
            bodyData = data
        }
        let body = bodyData.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let entry = Recorded(
            method: request.httpMethod ?? "GET",
            path: request.url?.path ?? "",
            headers: request.allHTTPHeaderFields ?? [:],
            body: body
        )
        Self.lock.lock()
        Self.recorded.append(entry)
        let handler = Self.handler
        Self.lock.unlock()

        let reply = handler?(entry) ?? Reply(status: 500, body: ["code": "no_stub"])
        let response = HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: "HTTP/1.1", headerFields: reply.headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: (try? JSONSerialization.data(withJSONObject: reply.body)) ?? Data())
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// A data source as GET /v1/data_sources/{id} returns it.
enum NotionFixtures {
    static let databaseID = "1f2e3d4c-5b6a-4987-a654-3210fedcba98"
    static let dataSourceID = "ds-1"

    static let database: [String: Any] = [
        "object": "database",
        "id": databaseID,
        "title": [["plain_text": "Toplantı görevleri"]],
        "data_sources": [["id": dataSourceID, "name": "Görevler"]],
    ]

    static func dataSource(_ properties: [String: [String: Any]]) -> [String: Any] {
        var all: [String: Any] = ["Name": ["id": "title", "name": "Name", "type": "title", "title": [String: Any]()]]
        for (name, value) in properties { all[name] = value.merging(["name": name]) { a, _ in a } }
        return ["object": "data_source", "id": dataSourceID, "properties": all]
    }

    static func select(_ options: [(id: String, name: String)]) -> [String: Any] {
        ["type": "select", "select": ["options": options.map { ["id": $0.id, "name": $0.name, "color": "default"] }]]
    }

    static let completeProperties: [String: [String: Any]] = [
        "Kategori": select(TaskCategory.allCases.map { ("c-\($0.rawValue)", $0.label) }),
        "Sahip": ["type": "rich_text", "rich_text": [String: Any]()],
        "Durum": select([("s-todo", "Yapılacak"), ("s-done", "Bitti")]),
        "Toplantı": ["type": "rich_text", "rich_text": [String: Any]()],
        "Tarih": ["type": "date", "date": [String: Any]()],
        "Alıntı": ["type": "rich_text", "rich_text": [String: Any]()],
        "Linear": ["type": "url", "url": [String: Any]()],
        "Qullaq Key": ["type": "rich_text", "rich_text": [String: Any]()],
    ]

    static func page(_ id: String) -> [String: Any] {
        ["object": "page", "id": id, "url": "https://www.notion.so/\(id)"]
    }
}
