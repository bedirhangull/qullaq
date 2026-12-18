//
//  NotionService.swift
//  Qullaq
//
//  The Notion connection as the UI sees it: token (Keychain only), the team database, and a
//  read-only check that the database can take Qullaq's tasks.
//

import Foundation

@MainActor
final class NotionService: ObservableObject {
    enum Status: Equatable {
        case notConfigured
        case checking
        /// Database title, plus how many properties the first send will add.
        case ready(title: String, missingProperties: Int)
        case failed(String)
    }

    @Published private(set) var status: Status = .notConfigured
    @Published private(set) var hasToken = false

    private let settings = AppSettings.shared
    /// Test seam: the URLSession every client uses.
    var session: URLSession = .shared

    init() {}

    func restore() {
        hasToken = Keychain.get(.notionToken)?.isEmpty == false
        status = isConfigured ? .ready(title: "", missingProperties: 0) : .notConfigured
        if isConfigured {
            Task { await checkConnection() }
        }
    }

    var isConfigured: Bool { hasToken && !settings.notionDatabaseID.isEmpty }

    /// The stored token masked for display ("ntn_••••a1b2"); the token itself never reaches a view.
    var maskedToken: String? {
        Keychain.get(.notionToken).map(NotionAPI.masked)
    }

    func setToken(_ token: String?) {
        let trimmed = token?.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.set(trimmed, for: .notionToken)
        hasToken = trimmed?.isEmpty == false
        Task { await checkConnection() }
    }

    /// Stores the database from a pasted URL or ID; returns false if it is not one.
    @discardableResult
    func setDatabase(_ input: String) -> Bool {
        guard let id = NotionAPI.databaseID(from: input) else { return false }
        settings.notionDatabaseID = id
        Task { await checkConnection() }
        return true
    }

    func makeClient() throws -> NotionClient {
        guard let token = Keychain.get(.notionToken), !token.isEmpty else { throw NotionError.missingToken }
        return NotionClient(token: token, session: session)
    }

    /// The connected database's real title, once a connection check has read it.
    var databaseTitle: String? {
        guard case .ready(let title, _) = status, !title.isEmpty, title != "Database" else { return nil }
        return title
    }

    /// Reads the database and its schema. Writes nothing.
    func checkConnection() async {
        guard isConfigured else {
            status = .notConfigured
            return
        }
        status = .checking
        do {
            let client = try makeClient()
            let database = try await client.retrieveDatabase(id: settings.notionDatabaseID)
            let dataSource = try await client.retrieveDataSource(id: database.dataSourceID)
            let plan = NotionSchemaPlan.make(for: dataSource)
            if !plan.conflicts.isEmpty { throw NotionError.schemaConflict(plan.conflicts) }
            if plan.titleProperty == nil { throw NotionError.noTitleProperty }
            status = .ready(title: database.title.isEmpty ? "Database" : database.title, missingProperties: plan.missingProperties.count)
        } catch {
            status = .failed(error.localizedDescription)
        }
    }
}
