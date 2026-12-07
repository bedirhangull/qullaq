//
//  LinearTaskMatching.swift
//  qullaq
//
//  Who a new Linear issue is assigned to and which label it gets, from a meeting task. Exact
//  matches only: no fuzzy guessing, and labels are never created.
//

import Foundation

enum LinearTaskMatching {
    /// The member whose name, display name or email equals the task owner (case- and
    /// whitespace-insensitive, Turkish lowercasing). "Ben", or one of `myNames` (the speaker
    /// name in settings), means the connected Linear user, if they are in the team. No match or
    /// more than one match → nil (left unassigned).
    static func assigneeID(owner: String?, members: [LinearMember], viewerID: String?, myNames: [String]) -> String? {
        guard let owner = owner.map(normalize), !owner.isEmpty else { return nil }
        let mine = Set((["Ben"] + myNames).map(normalize).filter { !$0.isEmpty })
        if mine.contains(owner) {
            guard let viewerID, members.contains(where: { $0.id == viewerID }) else { return nil }
            return viewerID
        }
        let matches = members.filter { member in
            [member.name, member.displayName, member.email].compactMap { $0 }.map(normalize).contains(owner)
        }
        return matches.count == 1 ? matches[0].id : nil
    }

    /// The label named like the category ("Bug", "Feature", "Araştırma"…, or its raw value),
    /// case-insensitive; nil if the team has none.
    static func labelID(for category: TaskCategory, labels: [LinearLabel]) -> String? {
        let names = Set([category.label, category.rawValue].map(normalize))
        return labels.first { names.contains(normalize($0.name)) }?.id
    }

    static func normalize(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
