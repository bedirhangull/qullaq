//
//  AnalysisCarryOver.swift
//  Qullaq
//
//  Reanalyzing a session replaces its analysis. What the user already did with the old one
//  (comments posted to Linear, issues created) must survive, or the buttons come back and the
//  same comment or issue can be written twice.
//

import Foundation

enum AnalysisCarryOver {
    /// `new` with the write state of `old` copied onto matching items.
    static func apply(old: MeetingAnalysis?, to new: MeetingAnalysis) -> MeetingAnalysis {
        guard let old else { return new }
        var result = new

        // Linear comments: same issue → same posted comment.
        var posted: [String: String] = [:]
        for context in old.taskContexts {
            if let url = context.postedCommentURL { posted[context.issueIdentifier.uppercased()] = url }
        }
        for index in result.taskContexts.indices where result.taskContexts[index].postedCommentURL == nil {
            result.taskContexts[index].postedCommentURL = posted[result.taskContexts[index].issueIdentifier.uppercased()]
        }

        // Created issues: same suggestion title → same issue. A created suggestion that the new
        // analysis no longer proposes is kept, so the created issue stays visible.
        let created = old.newTaskSuggestions.filter { $0.createdIssueIdentifier != nil }
        var unmatched = created
        for index in result.newTaskSuggestions.indices {
            let key = normalizedTitle(result.newTaskSuggestions[index].title)
            guard let match = unmatched.firstIndex(where: { normalizedTitle($0.title) == key }) else { continue }
            result.newTaskSuggestions[index].createdIssueIdentifier = unmatched[match].createdIssueIdentifier
            result.newTaskSuggestions[index].createdIssueURL = unmatched[match].createdIssueURL
            unmatched.remove(at: match)
        }
        result.newTaskSuggestions += unmatched
        return result
    }

    /// Case-, punctuation- and diacritic-insensitive form of a title ("Ödeme  hatası!" → "odeme hatasi").
    static func normalizedTitle(_ title: String) -> String {
        TranscriptMerger.tokens(title).joined(separator: " ")
    }
}
