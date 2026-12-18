//
//  TranscriptFormatter.swift
//  Qullaq
//
//  Plain-text and Markdown exports of a session.
//

import Foundation

enum TranscriptFormatter {
    static func plainText(_ segments: [TranscriptSegment], names: SpeakerNames) -> String {
        TranscriptChunker.lines(from: segments)
            .map { $0.formatted(names: names) }
            .joined(separator: "\n")
    }

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "d MMMM yyyy, HH:mm"
        return formatter
    }()

    static func durationText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 1 { return "1 dk'dan kısa" }
        if minutes < 60 { return "\(minutes) dk" }
        return "\(minutes / 60) sa \(minutes % 60) dk"
    }

    static func markdown(for session: MeetingSession, names: SpeakerNames) -> String {
        var out: [String] = []
        out.append("# \(session.title)")
        out.append("")
        var meta = [
            "**Tarih:** \(dateFormatter.string(from: session.startedAt))",
            "**Süre:** \(durationText(session.duration))",
            "**Mod:** \(session.mode == .meeting ? "Toplantı (mikrofon + sistem sesi)" : "Ortam (yalnızca mikrofon)")",
        ]
        if let event = session.calendarEvent, !event.attendees.isEmpty {
            meta.append("**Katılımcılar:** \(event.attendees.map(\.name).joined(separator: ", "))")
        }
        out.append(meta.joined(separator: "  \n"))

        if let analysis = session.analysis {
            out.append("")
            out.append("## Özet")
            out.append("")
            out.append(analysis.summary)

            if !analysis.decisions.isEmpty {
                out.append("")
                out.append("## Kararlar")
                out.append("")
                out.append(contentsOf: analysis.decisions.map { "- \($0)" })
            }

            if !analysis.taskContexts.isEmpty {
                out.append("")
                out.append("## İlgili görevler")
                for context in analysis.taskContexts {
                    out.append("")
                    let link = context.issueURL.map { "[\(context.issueIdentifier)](\($0))" } ?? context.issueIdentifier
                    out.append("### \(link) · \(context.issueTitle)")
                    out.append("")
                    out.append(context.summary)
                    out.append(contentsOf: LinearCommentFormatter.sections(for: context))
                }
            }

            if let tasks = analysis.tasks, !tasks.isEmpty {
                out.append("")
                out.append("## Görevler")
                out.append("")
                for task in tasks {
                    var line = "- **\(task.category.label):** \(task.title)"
                    if let owner = task.owner { line += " — \(owner)" }
                    if let identifier = task.linearIssueIdentifier { line += " (\(identifier))" }
                    out.append(line)
                    if let quote = task.quote {
                        out.append("  > \(quote.speaker): \(quote.text)")
                    }
                }
            }

            if !analysis.newTaskSuggestions.isEmpty {
                out.append("")
                out.append("## Yeni görev önerileri")
                out.append("")
                for suggestion in analysis.newTaskSuggestions {
                    let created = suggestion.createdIssueURL.map { " ([\(suggestion.createdIssueIdentifier ?? "Linear")](\($0)))" } ?? ""
                    out.append("- **\(suggestion.title)**\(created): \(suggestion.description)")
                }
            }
        }

        out.append("")
        out.append("## Transkript")
        out.append("")
        let transcript = plainText(session.segments, names: names)
        out.append(transcript.isEmpty ? "_Konuşma yazıya dökülmedi._" : transcript)
        out.append("")
        return out.joined(separator: "\n")
    }
}
