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

        // Notion pages and Linear sends: same task title → same page, issue or comment. Tasks
        // already sent but no longer found stay in the list; nothing written is updated or
        // deleted, and nothing is sent twice.
        if let oldTasks = old.tasks {
            func wasSent(_ task: MeetingTask) -> Bool { task.notionPageID != nil || task.isSentToLinear }
            var sentByTitle: [String: MeetingTask] = [:]
            for task in oldTasks where wasSent(task) {
                sentByTitle[normalizedTitle(task.title)] = task
            }
            var tasks = result.tasks ?? []
            for index in tasks.indices {
                guard let sent = sentByTitle.removeValue(forKey: normalizedTitle(tasks[index].title)) else { continue }
                if tasks[index].notionPageID == nil, sent.notionPageID != nil {
                    tasks[index].notionPageID = sent.notionPageID
                    tasks[index].notionPageURL = sent.notionPageURL
                    tasks[index].notionSentAt = sent.notionSentAt
                }
                if !tasks[index].isSentToLinear, sent.isSentToLinear {
                    tasks[index].linearIssueID = sent.linearIssueID
                    tasks[index].linearCreatedIssueIdentifier = sent.linearCreatedIssueIdentifier
                    tasks[index].linearCreatedIssueURL = sent.linearCreatedIssueURL
                    tasks[index].linearCommentID = sent.linearCommentID
                    tasks[index].linearCommentURL = sent.linearCommentURL
                    tasks[index].linearSentAt = sent.linearSentAt
                    // A comment belongs to the issue it was posted on; keep that link.
                    if sent.linearCommentID != nil {
                        tasks[index].linearIssueIdentifier = sent.linearIssueIdentifier
                        tasks[index].linearIssueURL = sent.linearIssueURL
                    }
                }
            }
            let leftovers = oldTasks.filter { task in
                wasSent(task) && sentByTitle[normalizedTitle(task.title)] != nil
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
