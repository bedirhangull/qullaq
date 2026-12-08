//
//  LinearCommentFormatter.swift
//  Qullaq
//
//  Markdown bodies for Linear comments and issues created from a meeting.
//

import Foundation

enum LinearCommentFormatter {
    static func comment(for context: TaskContext, session: MeetingSession) -> String {
        var out: [String] = []
        out.append("### qullaq toplantı notu: \(session.title)")
        out.append("_\(sourceLine(for: session))_")
        out.append("")
        out.append(context.summary)
        out.append(contentsOf: sections(for: context))
        out.append("")
        out.append("---")
        out.append("_Toplantı transkriptinden qullaq ile çıkarıldı._")
        return out.joined(separator: "\n")
    }

    static func issueDescription(for suggestion: TaskSuggestion, session: MeetingSession) -> String {
        """
        \(suggestion.description)

        ---
        _Kaynak: \(sourceLine(for: session)). qullaq ile oluşturuldu._
        """
    }

    /// A comment on the issue a meeting task matched: meeting, date, task and quote.
    static func taskComment(for task: MeetingTask, session: MeetingSession) -> String {
        var out: [String] = []
        out.append("### qullaq toplantı notu: \(session.title)")
        out.append("_\(sourceLine(for: session))_")
        out.append("")
        out.append("**Görev:** \(task.title)")
        var details = ["Kategori: \(task.category.label)"]
        if let owner = task.owner?.trimmingCharacters(in: .whitespacesAndNewlines), !owner.isEmpty {
            details.append("Sorumlu: \(owner)")
        }
        out.append(details.joined(separator: " · "))
        if let quote = quoteLine(task.quote, limit: nil) {
            out.append("")
            out.append(quote)
        }
        out.append("")
        out.append("---")
        out.append("_qullaq ile oluşturuldu._")
        return out.joined(separator: "\n")
    }

    /// The description of a new issue made from a meeting task: meeting, date, a short quote
    /// (≤ 200 characters), the Notion page if the task went there too, and the footer.
    static func taskIssueDescription(for task: MeetingTask, session: MeetingSession) -> String {
        var out: [String] = []
        out.append("**Toplantı:** \(session.title)")
        out.append("**Tarih:** \(TranscriptFormatter.dateFormatter.string(from: session.startedAt))")
        if let quote = quoteLine(task.quote, limit: quoteLimit) {
            out.append("")
            out.append(quote)
        }
        if let notion = task.notionPageURL, !notion.isEmpty {
            out.append("")
            out.append("[Notion sayfası](\(notion))")
        }
        out.append("")
        out.append("---")
        out.append("_qullaq ile oluşturuldu._")
        return out.joined(separator: "\n")
    }

    static let quoteLimit = 200

    static func quoteLine(_ quote: Quote?, limit: Int?) -> String? {
        guard let quote else { return nil }
        var text = quote.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let limit, text.count > limit {
            text = String(text.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
        }
        let speaker = quote.speaker.trimmingCharacters(in: .whitespaces)
        return speaker.isEmpty ? "> \"\(text)\"" : "> \"\(text)\" — \(speaker)"
    }

    /// Decision / requirement / question / action / quote sections; empty ones are left out.
    static func sections(for context: TaskContext) -> [String] {
        var out: [String] = []
        func bullets(_ title: String, _ items: [String]) {
            let clean = items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            guard !clean.isEmpty else { return }
            out.append("")
            out.append("**\(title)**")
            out.append(contentsOf: clean.map { "- \($0)" })
        }
        bullets("Kararlar", context.decisions)
        bullets("Gereksinimler", context.requirements)
        bullets("Açık sorular", context.openQuestions)

        let actions = context.actionItems.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if !actions.isEmpty {
            out.append("")
            out.append("**Aksiyonlar**")
            for item in actions {
                let owner = item.owner.flatMap { $0.isEmpty ? nil : " (\($0))" } ?? ""
                out.append("- [ ] \(item.text)\(owner)")
            }
        }

        let quotes = context.quotes.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        if !quotes.isEmpty {
            out.append("")
            out.append("**Alıntılar**")
            for quote in quotes {
                let time = quote.timestamp.flatMap { $0.isEmpty ? nil : ", \($0)" } ?? ""
                out.append("> \"\(quote.text)\" — \(quote.speaker)\(time)")
                out.append("")
            }
            if out.last == "" { out.removeLast() }
        }
        return out
    }

    static func sourceLine(for session: MeetingSession) -> String {
        var parts = [TranscriptFormatter.dateFormatter.string(from: session.startedAt)]
        if let event = session.calendarEvent, !event.attendees.isEmpty {
            parts.append(event.attendees.map(\.name).joined(separator: ", "))
        }
        return parts.joined(separator: " · ")
    }
}
