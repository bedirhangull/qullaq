//
//  NotionSchema.swift
//  Qullaq
//
//  The properties Qullaq writes into the team's task database, and the plan for an existing
//  database: what is missing (added), which select options are missing (added), what clashes
//  (left alone; sending stops with a clear error). The title property is whatever the database
//  already uses as its title.
//

import Foundation

enum NotionProperty {
    static let category = "Kategori"
    static let owner = "Sahip"
    static let status = "Durum"
    static let meeting = "Toplantı"
    static let date = "Tarih"
    static let quote = "Alıntı"
    static let linear = "Linear"
    static let key = "Qullaq Key"

    static let statusTodo = "Yapılacak"
    static let quoteLimit = 200
    /// Notion's rich_text content limit.
    static let textLimit = 2_000

    /// Property name → Notion type, and the select options Qullaq needs.
    static let required: [(name: String, type: String, options: [String])] = [
        (category, "select", TaskCategory.allCases.map(\.label)),
        (owner, "rich_text", []),
        (status, "select", [statusTodo]),
        (meeting, "rich_text", []),
        (date, "date", []),
        (quote, "rich_text", []),
        (linear, "url", []),
        (key, "rich_text", []),
    ]
}

struct NotionSchemaPlan: Equatable {
    var titleProperty: String?
    /// Qullaq's property name → the name the database actually uses ("kategori" for "Kategori").
    var names: [String: String]
    var missingProperties: [String]
    /// Property → option names to add.
    var missingOptions: [String: [String]]
    var conflicts: [String]

    var needsUpdate: Bool { !missingProperties.isEmpty || !missingOptions.isEmpty }

    /// Compares the data source with `NotionProperty.required`. Names and option names match
    /// case- and surrounding-space-insensitively, like Notion does.
    static func make(for dataSource: NotionDataSource) -> NotionSchemaPlan {
        func key(_ name: String) -> String { name.trimmingCharacters(in: .whitespaces).lowercased() }
        var byName: [String: NotionPropertySchema] = [:]
        for (name, property) in dataSource.properties { byName[key(name)] = property }

        let title = dataSource.properties.values.first { $0.type == "title" }?.name
        var missing: [String] = []
        var options: [String: [String]] = [:]
        var conflicts: [String] = []
        var names: [String: String] = [:]
        for required in NotionProperty.required {
            guard let existing = byName[key(required.name)] else {
                missing.append(required.name)
                names[required.name] = required.name
                continue
            }
            names[required.name] = existing.name
            guard existing.type == required.type else {
                conflicts.append("\"\(existing.name)\" \(existing.type) türünde, \(required.type) olmalı")
                continue
            }
            let have = Set(existing.options.map { key($0.name) })
            let lacking = required.options.filter { !have.contains(key($0)) }
            if !lacking.isEmpty { options[existing.name] = lacking }
        }
        return NotionSchemaPlan(titleProperty: title, names: names, missingProperties: missing, missingOptions: options, conflicts: conflicts)
    }

    /// The `properties` body for PATCH /v1/data_sources/{id}. Select option lists replace the
    /// existing list, so every existing option is sent back by id before the new names.
    func patch(for dataSource: NotionDataSource) -> [String: Any] {
        var patch: [String: Any] = [:]
        for name in missingProperties {
            guard let spec = NotionProperty.required.first(where: { $0.name == name }) else { continue }
            if spec.type == "select" {
                patch[name] = ["select": ["options": spec.options.map { ["name": $0] }]]
            } else {
                patch[name] = [spec.type: [String: Any]()]
            }
        }
        for (name, newOptions) in missingOptions {
            let existing = dataSource.properties[name]?.options ?? []
            let kept: [[String: Any]] = existing.map { option in
                if let id = option.id { return ["id": id] }
                return ["name": option.name]
            }
            patch[name] = ["select": ["options": kept + newOptions.map { ["name": $0] }]]
        }
        return patch
    }
}
