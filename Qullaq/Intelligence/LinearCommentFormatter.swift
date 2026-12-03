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
        out.append("### Qullaq toplantı notu: \(session.title)")
        out.append("_\(sourceLine(for: session))_")
        out.append("")
        out.append(context.summary)
        out.append(contentsOf: sections(for: context))
        out.append("")
        out.append("---")
        out.append("_Toplantı transkriptinden Qullaq ile çıkarıldı._")
        return out.joined(separator: "\n")
    }

    static func issueDescription(for suggestion: TaskSuggestion, session: MeetingSession) -> String {
        """
        \(suggestion.description)

        ---
        _Kaynak: \(sourceLine(for: session)). Qullaq ile oluşturuldu._
        """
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
