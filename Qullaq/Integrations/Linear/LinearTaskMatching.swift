//
//  LinearTaskMatching.swift
//  qullaq
//
//  Who a new Linear issue is assigned to and which label it gets, from a meeting task. Exact
//  matches only: no fuzzy guessing, and labels are never created.
//

import Foundation

enum LinearTaskMatching {
    /// The assignee outcome, with the reason when nobody is assigned.
    enum AssigneeMatch: Equatable {
        case matched(LinearMember)
        /// The task has no owner.
        case noOwner
        /// The owner is "Ben" / the user, but the connected Linear user isn't in the team.
        case meNotInTeam(owner: String)
        case noMember(owner: String)
        case ambiguous(owner: String, count: Int)
        /// The team directory could not be loaded.
        case noDirectory

        var id: String? {
            if case let .matched(member) = self { return member.id }
            return nil
        }
    }

    /// The label outcome, with the names that were looked for when none matched.
    enum LabelMatch: Equatable {
        case matched(LinearLabel)
        case notFound(names: [String])
        case noDirectory

        var id: String? {
            if case let .matched(label) = self { return label.id }
            return nil
        }
    }

    /// The member whose name, display name or email equals the task owner (case- and
    /// whitespace-insensitive, Turkish lowercasing). "Ben", or one of `myNames` (the speaker
    /// name in settings), means the connected Linear user, if they are in the team. No match or
    /// more than one match → left unassigned.
    static func assignee(owner rawOwner: String?, members: [LinearMember], viewerID: String?, myNames: [String]) -> AssigneeMatch {
        guard let rawOwner, case let owner = normalize(rawOwner), !owner.isEmpty else { return .noOwner }
        let mine = Set((["Ben"] + myNames).map(normalize).filter { !$0.isEmpty })
        if mine.contains(owner) {
            guard let viewerID, let me = members.first(where: { $0.id == viewerID }) else { return .meNotInTeam(owner: rawOwner) }
            return .matched(me)
        }
        let matches = members.filter { member in
            [member.name, member.displayName, member.email].compactMap { $0 }.map(normalize).contains(owner)
        }
        switch matches.count {
        case 1: return .matched(matches[0])
        case 0: return .noMember(owner: rawOwner)
        default: return .ambiguous(owner: rawOwner, count: matches.count)
        }
    }

    static func assigneeID(owner: String?, members: [LinearMember], viewerID: String?, myNames: [String]) -> String? {
        assignee(owner: owner, members: members, viewerID: viewerID, myNames: myNames).id
    }

    /// The label named like the category ("Bug", "Feature", "Araştırma"…, or its raw value),
    /// case-insensitive; never created when the team has none.
    static func label(for category: TaskCategory, labels: [LinearLabel]) -> LabelMatch {
        let candidates = [category.label, category.rawValue]
        let names = Set(candidates.map(normalize))
        if let label = labels.first(where: { names.contains(normalize($0.name)) }) { return .matched(label) }
        var seen = Set<String>()
        return .notFound(names: candidates.filter { seen.insert(normalize($0)).inserted })
    }

    static func labelID(for category: TaskCategory, labels: [LinearLabel]) -> String? {
        label(for: category, labels: labels).id
    }

    static func normalize(_ text: String) -> String {
        text.lowercased(with: Locale(identifier: "tr_TR"))
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
