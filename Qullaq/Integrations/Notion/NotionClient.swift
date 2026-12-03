//
//  NotionClient.swift
//  Qullaq
//
//  Minimal Notion REST client for one team database: read the database and its data source,
//  add missing properties, find a page by key, create a page. Auth is an internal integration
//  token (Keychain `notion.token`); it is never logged.
//
//  API version 2026-12-01 (verified against developers.notion.com on 2026-12-03):
//  - schema lives on the data source: GET /v1/databases/{id} → data_sources[].id,
//    GET/PATCH /v1/data_sources/{id}
//  - PATCH select.options REPLACES the list ("Omitted options are removed. New names add
//    options."), so existing options are always sent back by id
//  - POST /v1/data_sources/{id}/query with {"filter":{"property":…,"rich_text":{"equals":…}}}
//    (shape from the filter reference's condition table; the page's own example uses "contains")
//  - POST /v1/pages with parent {"type":"data_source_id","data_source_id":…}
//  - 429/529 carry Retry-After (seconds); 5xx on writes must not be repeated blindly; a 503 on
//    create may still have committed (additional_data.committed_resource_id)
//  - no documented idempotency key: callers look a page up by its key before creating it
//

import Foundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "Notion")

enum NotionAPI {
    /// The one place the API version lives.
    static let version = "2026-12-01"
    static let baseURL = URL(string: "https://api.notion.com/v1/")!

    /// Accepts a database URL or a bare ID (with or without dashes) and returns the dashed UUID form.
    static func databaseID(from input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        // In a Notion URL the ID is the last 32 hex characters of the path, before "?v=".
        let path = trimmed.split(separator: "?").first.map(String.init) ?? trimmed
        let hex = path.replacingOccurrences(of: "-", with: "").lowercased()
        guard let regex = try? NSRegularExpression(pattern: "[0-9a-f]{32}"),
              let match = regex.matches(in: hex, range: NSRange(hex.startIndex..., in: hex)).last,
              let range = Range(match.range, in: hex) else { return nil }
        let id = Array(hex[range])
        let groups = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(id[$0]) }
        return groups.joined(separator: "-")
    }

    /// "Bearer abcd…wxyz" style masking for the UI.
    static func masked(_ token: String) -> String {
        guard token.count > 10 else { return String(repeating: "•", count: token.count) }
        return "\(token.prefix(4))••••\(token.suffix(4))"
    }
}

// MARK: - Errors

enum NotionError: LocalizedError, Equatable {
    case missingToken
    case missingDatabase
    case invalidDatabaseID
    case noDataSource
    case http(status: Int, code: String, message: String)
    case invalidResponse(String)
    case schemaConflict([String])
    case noTitleProperty

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Notion token girilmemiş."
        case .missingDatabase:
            return "Notion database seçilmemiş."
        case .invalidDatabaseID:
            return "Database bağlantısı ya da ID'si okunamadı."
        case .noDataSource:
            return "Database'de veri kaynağı bulunamadı."
        case .noTitleProperty:
            return "Database'de başlık (title) alanı yok."
        case .schemaConflict(let conflicts):
            return "Database şeması uyumsuz, değiştirilmedi: \(conflicts.joined(separator: "; "))."
        case .invalidResponse(let detail):
            return "Notion yanıtı okunamadı (\(detail))."
        case .http(let status, let code, let message):
            switch (status, code) {
            case (401, _):
                return "Notion token geçersiz."
            case (403, _):
                return "Integration'ın bu işlem için yetkisi yok (Notion › Integration › Capabilities: içerik okuma, ekleme, güncelleme)."
            case (404, _):
                return "Database bulunamadı ya da integration'a paylaşılmamış (database › ••• › Connections)."
            case (429, _):
                return "Notion hız sınırına takıldı; biraz sonra tekrar denenecek."
            case (400, _):
                return "Notion isteği reddetti: \(message)"
            default:
                return "Notion hatası \(status) \(code): \(message)"
            }
        }
    }

    var isRetryable: Bool {
        if case .http(let status, _, _) = self { return status == 429 || status >= 500 }
        return false
    }
}

// MARK: - Response shapes

struct NotionPageRef: Equatable, Sendable {
    var id: String
    var url: String
}

struct NotionPropertySchema: Equatable, Sendable {
    struct Option: Equatable, Sendable {
        var id: String?
        var name: String
    }
    var name: String
    var type: String
    /// For select / multi_select / status.
    var options: [Option]
}

struct NotionDataSource: Equatable, Sendable {
    var id: String
    var properties: [String: NotionPropertySchema]
}

// MARK: - Client

final class NotionClient: @unchecked Sendable {
    typealias Sleep = @Sendable (TimeInterval) async throws -> Void

    private let token: String
    private let session: URLSession
    private let sleep: Sleep
    private let maxRetries: Int

    init(
        token: String,
        session: URLSession = .shared,
        maxRetries: Int = 3,
        sleep: @escaping Sleep = { try await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }
    ) {
        self.token = token
        self.session = session
        self.maxRetries = maxRetries
        self.sleep = sleep
    }

    /// GET /v1/databases/{id} → the first data source's ID and the database title.
    func retrieveDatabase(id: String) async throws -> (title: String, dataSourceID: String) {
        let object = try await send("GET", "databases/\(id)", idempotent: true)
        guard let sources = object["data_sources"] as? [[String: Any]], let first = sources.first?["id"] as? String else {
            throw NotionError.noDataSource
        }
        let title = (object["title"] as? [[String: Any]])?.compactMap { $0["plain_text"] as? String }.joined() ?? ""
        return (title, first)
    }

    func retrieveDataSource(id: String) async throws -> NotionDataSource {
        try Self.dataSource(from: try await send("GET", "data_sources/\(id)", idempotent: true))
    }

    /// PATCH /v1/data_sources/{id} with a `properties` patch (see `NotionSchemaPlan.patch`).
    func updateDataSource(id: String, properties: [String: Any]) async throws -> NotionDataSource {
        let object = try await send("PATCH", "data_sources/\(id)", body: ["properties": properties], idempotent: false)
        return try Self.dataSource(from: object)
    }

    /// Pages whose rich_text `property` equals `value` (at most `limit`).
    func queryPages(dataSourceID: String, property: String, equals value: String, limit: Int = 5) async throws -> [NotionPageRef] {
        let body: [String: Any] = [
            "filter": ["property": property, "rich_text": ["equals": value]],
            "page_size": limit,
        ]
        // A query only reads, so retrying it is safe.
        let object = try await send("POST", "data_sources/\(dataSourceID)/query", body: body, idempotent: true)
        let results = object["results"] as? [[String: Any]] ?? []
        return results.compactMap(Self.pageRef)
    }

    /// POST /v1/pages. Never retried on 5xx: a 503 may already have created the page, in which
    /// case its committed ID is returned.
    func createPage(dataSourceID: String, properties: [String: Any]) async throws -> NotionPageRef {
        let body: [String: Any] = [
            "parent": ["type": "data_source_id", "data_source_id": dataSourceID],
            "properties": properties,
        ]
        do {
            let object = try await send("POST", "pages", body: body, idempotent: false)
            guard let ref = Self.pageRef(object) else { throw NotionError.invalidResponse("sayfa kimliği yok") }
            return ref
        } catch let failure as CommittedWrite {
            return NotionPageRef(id: failure.resourceID, url: Self.pageURL(id: failure.resourceID))
        }
    }

    // MARK: - Transport

    /// A 503 whose body says the write was saved anyway.
    private struct CommittedWrite: Error {
        var resourceID: String
    }

    private func send(_ method: String, _ path: String, body: [String: Any]? = nil, idempotent: Bool) async throws -> [String: Any] {
        var request = URLRequest(url: NotionAPI.baseURL.appendingPathComponent(path), timeoutInterval: 30)
        request.httpMethod = method
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue(NotionAPI.version, forHTTPHeaderField: "Notion-Version")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        var attempt = 0
        while true {
            attempt += 1
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw NotionError.invalidResponse("HTTP yanıtı yok") }
            let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            if (200..<300).contains(http.statusCode) { return object }

            let code = object["code"] as? String ?? ""
            let message = object["message"] as? String ?? ""
            let additional = object["additional_data"] as? [String: Any]
            logger.error("Notion \(method, privacy: .public) \(path.split(separator: "/").first ?? "", privacy: .public) → \(http.statusCode) \(code, privacy: .public)")

            if http.statusCode == 503, !idempotent, let committed = additional?["committed_resource_id"] as? String, !committed.isEmpty {
                throw CommittedWrite(resourceID: committed)
            }
            let blocked = (additional?["rate_limit_reason"] as? String) == "public_api_request_blocked"
            let throttled = http.statusCode == 429 || http.statusCode == 529
            let transient = idempotent && (http.statusCode == 409 || [500, 502, 503, 504].contains(http.statusCode))
            guard attempt <= maxRetries, !blocked, throttled || transient else {
                throw NotionError.http(status: http.statusCode, code: code, message: message)
            }
            try await sleep(Self.retryDelay(http, attempt: attempt))
        }
    }

    static func retryDelay(_ response: HTTPURLResponse, attempt: Int) -> TimeInterval {
        if let header = response.value(forHTTPHeaderField: "Retry-After"), let seconds = TimeInterval(header) {
            return min(max(seconds, 0), 60)
        }
        return min(pow(2, Double(attempt - 1)), 8)
    }

    // MARK: - Parsing

    static func pageRef(_ object: [String: Any]) -> NotionPageRef? {
        guard let id = object["id"] as? String else { return nil }
        return NotionPageRef(id: id, url: object["url"] as? String ?? pageURL(id: id))
    }

    static func pageURL(id: String) -> String {
        "https://www.notion.so/\(id.replacingOccurrences(of: "-", with: ""))"
    }

    static func dataSource(from object: [String: Any]) throws -> NotionDataSource {
        guard let id = object["id"] as? String, let properties = object["properties"] as? [String: Any] else {
            throw NotionError.invalidResponse("veri kaynağı şeması yok")
        }
        var schema: [String: NotionPropertySchema] = [:]
        for (name, value) in properties {
            guard let property = value as? [String: Any], let type = property["type"] as? String else { continue }
            let config = property[type] as? [String: Any]
            let options = (config?["options"] as? [[String: Any]] ?? []).compactMap { option -> NotionPropertySchema.Option? in
                guard let optionName = option["name"] as? String else { return nil }
                return .init(id: option["id"] as? String, name: optionName)
            }
            schema[name] = NotionPropertySchema(name: property["name"] as? String ?? name, type: type, options: options)
        }
        return NotionDataSource(id: id, properties: schema)
    }
}
