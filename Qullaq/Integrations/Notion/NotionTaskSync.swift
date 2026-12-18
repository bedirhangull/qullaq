//
//  NotionTaskSync.swift
//  Qullaq
//
//  Sends a session's tasks to the team database, once each:
//  1. a task that already has a notionPageID is skipped (state carried across reanalysis),
//  2. otherwise its key (session ID + normalized title) is looked up in "Qullaq Key",
//  3. only when no page has that key is a page created.
//  Existing pages are never updated or deleted. Missing properties / select options are added
//  first; a property of the wrong type stops the send without touching the schema.
//

import Foundation

struct NotionTaskSync {
    let client: NotionClient
    let databaseID: String

    /// "<session uuid>:<normalized title>", the value stored in "Qullaq Key".
    static func key(sessionID: UUID, title: String) -> String {
        "\(sessionID.uuidString.lowercased()):\(String(AnalysisCarryOver.normalizedTitle(title).prefix(300)))"
    }

    /// Makes the database ready and sends every unsent task. `onSent` runs after each page so a
    /// crash midway never loses what was already created. Throws on the first failure.
    func send(
        _ tasks: [MeetingTask],
        session: MeetingSession,
        onSent: @MainActor (_ title: String, _ page: NotionPageRef) -> Void
    ) async throws -> Int {
        let pending = tasks.filter { $0.notionPageID == nil }
        guard !pending.isEmpty else { return 0 }

        let database = try await client.retrieveDatabase(id: databaseID)
        var dataSource = try await client.retrieveDataSource(id: database.dataSourceID)
        var plan = NotionSchemaPlan.make(for: dataSource)
        guard plan.conflicts.isEmpty else { throw NotionError.schemaConflict(plan.conflicts) }
        if plan.needsUpdate {
            dataSource = try await client.updateDataSource(id: database.dataSourceID, properties: plan.patch(for: dataSource))
            plan = NotionSchemaPlan.make(for: dataSource)
            guard plan.conflicts.isEmpty else { throw NotionError.schemaConflict(plan.conflicts) }
        }
        guard let titleProperty = plan.titleProperty else { throw NotionError.noTitleProperty }

        var sent = 0
        for task in pending {
            let key = Self.key(sessionID: session.id, title: task.title)
            let keyProperty = plan.names[NotionProperty.key] ?? NotionProperty.key
            let page: NotionPageRef
            if let existing = try await client.queryPages(dataSourceID: database.dataSourceID, property: keyProperty, equals: key, limit: 1).first {
                page = existing
            } else {
                let properties = Self.properties(for: task, session: session, key: key, titleProperty: titleProperty, names: plan.names)
                page = try await client.createPage(dataSourceID: database.dataSourceID, properties: properties)
                sent += 1
            }
            await onSent(task.title, page)
        }
        return sent
    }

    // MARK: - Page properties

    static func properties(
        for task: MeetingTask,
        session: MeetingSession,
        key: String,
        titleProperty: String,
        names: [String: String] = [:]
    ) -> [String: Any] {
        func name(_ property: String) -> String { names[property] ?? property }
        var properties: [String: Any] = [
            titleProperty: ["title": text(task.title)],
            name(NotionProperty.category): ["select": ["name": task.category.label]],
            name(NotionProperty.status): ["select": ["name": NotionProperty.statusTodo]],
            name(NotionProperty.meeting): ["rich_text": text(session.title)],
            name(NotionProperty.date): ["date": ["start": isoDate(session.startedAt)]],
            name(NotionProperty.key): ["rich_text": text(key)],
            name(NotionProperty.owner): ["rich_text": text(task.owner ?? "")],
            name(NotionProperty.quote): ["rich_text": text(
                task.quote.map { TaskContextExtractor.truncated($0.text, to: NotionProperty.quoteLimit) } ?? ""
            )],
        ]
        if let url = task.linearIssueURL, !url.isEmpty {
            properties[name(NotionProperty.linear)] = ["url": url]
        }
        return properties
    }

    /// A rich text array with one text run, cut to Notion's 2,000-character limit; empty for "".
    static func text(_ content: String) -> [[String: Any]] {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return [["type": "text", "text": ["content": String(trimmed.prefix(NotionProperty.textLimit))]]]
    }

    /// "2026-12-03T10:00:00+03:00" in the Mac's time zone.
    static func isoDate(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = timeZone
        return formatter.string(from: date)
    }
}
