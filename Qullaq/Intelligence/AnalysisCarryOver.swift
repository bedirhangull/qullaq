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
    /// `new` with the write state of `old` (Linear comments, created issues, Notion pages) copied
    /// onto matching items.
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

        // Notion pages: same task title → same page. Tasks already sent but no longer found stay
        // in the list; their pages are neither updated nor deleted.
        if let oldTasks = old.tasks {
            var sentByTitle: [String: MeetingTask] = [:]
            for task in oldTasks where task.notionPageID != nil {
                sentByTitle[normalizedTitle(task.title)] = task
            }
            var tasks = result.tasks ?? []
            for index in tasks.indices where tasks[index].notionPageID == nil {
                guard let sent = sentByTitle.removeValue(forKey: normalizedTitle(tasks[index].title)) else { continue }
                tasks[index].notionPageID = sent.notionPageID
                tasks[index].notionPageURL = sent.notionPageURL
                tasks[index].notionSentAt = sent.notionSentAt
            }
            let leftovers = oldTasks.filter { task in
                task.notionPageID != nil && sentByTitle[normalizedTitle(task.title)] != nil
            }
            tasks += leftovers
            if result.tasks != nil || !tasks.isEmpty { result.tasks = tasks }
        }
        return result
    }

    /// Case-, punctuation- and diacritic-insensitive form of a title ("Ödeme  hatası!" → "odeme hatasi").
    static func normalizedTitle(_ title: String) -> String {
        TranscriptMerger.tokens(title).joined(separator: " ")
    }
}
