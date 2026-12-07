//
//  AnalysisPrompts.swift
//  Qullaq
//
//  Prompt text for the transcript → Linear context pipeline.
//

import Foundation

enum AnalysisPrompts {
    static func system(names: SpeakerNames) -> String {
        """
        You are Qullaq, a meeting assistant that lives in the user's MacBook notch. The user just finished a meeting. You get its transcript, transcribed locally with Whisper, and the user's open Linear issues. Your job is to give the user command over their tasks: for every Linear issue that was genuinely discussed, pull out the context they need to act on it, and note concrete work that fits no existing issue.

        How the transcript was made:
        - Lines look like "[mm:ss] Speaker: text".
        - "\(names.me)" is the user's own microphone. "\(names.them)" is everything that came out of the computer's speakers, i.e. the other people on an online call; they are not separated by person, so use the attendee list and the conversation to tell who said what when it matters. In room recordings there is only the microphone and several people can share one label.
        - Whisper mishears names, product terms and issue identifiers. Fix them silently when the intended word is clear from context.

        Rules:
        - Link an issue only when the meeting actually talked about its subject. People rarely say identifiers aloud; they describe the work ("the invite email bug", "the scorecard thing Sara mentioned"). Match on meaning, and do not link an issue just because a word from its title appears.
        - Never invent issue identifiers. Use only identifiers from the candidate list, exactly as written there. Concrete work that fits no candidate goes into the new-work list instead.
        - relevance: "high" = discussed directly with decisions, requirements or work items; "medium" = discussed briefly or as a dependency; "low" = touched in passing. Leave out issues that were not discussed at all.
        - Be concrete and short. Capture decisions, requirements and acceptance criteria, numbers, dates, deadlines, owners and open questions. No filler, no remarks about the transcript or its quality.
        - Action items: one clear task each, with an owner when the meeting named or clearly implied one (otherwise null).
        - Quotes: short verbatim excerpts from the transcript (minimal cleanup allowed) with the speaker label and the [mm:ss] timestamp of the line they come from.
        - Write every prose field in the language the meeting was held in (usually Turkish). Keep identifiers, product names and code terms as spoken.
        - If nothing in the meeting relates to any issue, return empty lists. That is a valid answer.

        Tasks (the tasks list covers the whole conversation, not only Linear work):
        - Every concrete piece of work someone took on, was asked to do, or the meeting agreed must happen. Skip vague wishes and things already done.
        - title: short, actionable, in the meeting's language.
        - category: "bug" (something broken to fix), "feature" (new or changed functionality), "research" (find out, compare, investigate), "follow_up" (contact someone, check back, send something), "meeting" (set up or prepare a meeting), "other".
        - owner: the person named or clearly implied, as said in the meeting; otherwise null.
        - quote: one short verbatim excerpt (at most 200 characters) that shows the task, with speaker and [mm:ss] timestamp; null if no line shows it clearly.
        - linearIssueIdentifier: a candidate issue identifier when the task is part of that issue's work, else null. Never invent one.
        """
    }

    /// Titles from the previous analysis, so the same task keeps the same title on reanalysis.
    static func previousTasksBlock(_ titles: [String]) -> String {
        guard !titles.isEmpty else { return "" }
        return """

        <previous_task_titles>
        \(titles.map { "- \($0)" }.joined(separator: "\n"))
        </previous_task_titles>
        This meeting was analyzed before. When a task is the same as one of these, use that exact title, character for character. New tasks get new titles.
        """
    }

    static func meetingBlock(session: MeetingSession, names: SpeakerNames) -> String {
        var lines: [String] = []
        lines.append("Başlık: \(session.title)")
        lines.append("Tarih: \(TranscriptFormatter.dateFormatter.string(from: session.startedAt))")
        lines.append("Süre: \(TranscriptFormatter.durationText(session.duration))")
        lines.append("Kayıt modu: \(session.mode == .meeting ? "online toplantı (mikrofon + sistem sesi)" : "ortam kaydı (yalnızca mikrofon)")")
        lines.append("Kullanıcı: \(names.me) (mikrofondaki ses)")
        if let event = session.calendarEvent {
            if !event.attendees.isEmpty {
                let attendees = event.attendees.map { attendee in
                    attendee.email.map { "\(attendee.name) <\($0)>" } ?? attendee.name
                }
                lines.append("Takvimdeki katılımcılar: \(attendees.joined(separator: ", "))")
            }
            if let organizer = event.organizer, !organizer.isEmpty {
                lines.append("Düzenleyen: \(organizer)")
            }
            if let notes = event.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                lines.append("Takvim notu: \(String(notes.prefix(600)).replacingOccurrences(of: "\n", with: " "))")
            }
        }
        return "<meeting>\n\(lines.joined(separator: "\n"))\n</meeting>"
    }

    static func issueLine(_ issue: LinearIssue) -> String {
        var parts = ["\(issue.identifier) | \(issue.title)"]
        if let state = issue.stateName { parts.append("durum: \(state)") }
        if let project = issue.projectName { parts.append("proje: \(project)") }
        if let assignee = issue.assigneeName { parts.append("atanan: \(assignee)") }
        if !issue.labels.isEmpty { parts.append("etiketler: \(issue.labels.joined(separator: ", "))") }
        if let description = issue.description?.trimmingCharacters(in: .whitespacesAndNewlines), !description.isEmpty {
            let flat = description
                .replacingOccurrences(of: "\r", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "  ", with: " ")
            let short = flat.count > 300 ? String(flat.prefix(300)) + "…" : flat
            parts.append("açıklama: \(short)")
        }
        return parts.joined(separator: " | ")
    }

    static let noIssuesNote = "(yok: Linear bağlı değil ya da açık görev yok; taskContexts boş kalmalı)"
    static let noMentionsNote = "(hiçbir parçada aday görev konuşulmadı; taskContexts boş kalmalı)"

    static func issuesBlock(_ issues: [LinearIssue], emptyNote: String = noIssuesNote) -> String {
        guard !issues.isEmpty else {
            return "<candidate_issues>\n\(emptyNote)\n</candidate_issues>"
        }
        return "<candidate_issues>\n\(issues.map(issueLine).joined(separator: "\n"))\n</candidate_issues>"
    }

    static func singlePass(session: MeetingSession, issues: [LinearIssue], transcript: String, names: SpeakerNames, previousTaskTitles: [String] = []) -> String {
        """
        \(meetingBlock(session: session, names: names))

        \(issuesBlock(issues))

        <transcript>
        \(transcript)
        </transcript>

        Produce:
        - summary: 3 to 6 sentences on what the meeting was about and where it landed.
        - decisions: the meeting-level decisions.
        - taskContexts: one entry per candidate issue that was discussed, most relevant first.
        - newTaskSuggestions: up to 5 concrete pieces of work that were agreed or clearly needed but match no candidate issue. Title short and actionable; description 1 to 3 sentences with the context from the meeting.
        - tasks: every task from the conversation, categorized, without duplicates.\(previousTasksBlock(previousTaskTitles))
        """
    }

    static func mapChunk(session: MeetingSession, issues: [LinearIssue], chunk: TranscriptChunk, total: Int, names: SpeakerNames) -> String {
        """
        \(meetingBlock(session: session, names: names))

        \(issuesBlock(issues))

        <transcript_part index="\(chunk.index + 1)" of="\(total)" from="\(TranscriptTime.format(chunk.startTime))" to="\(TranscriptTime.format(chunk.endTime))">
        \(chunk.text)
        </transcript_part>

        This is part \(chunk.index + 1) of \(total) of the transcript; consecutive parts overlap by a couple of lines. Take notes on this part only:
        - chunkSummary: 2 to 4 sentences on what this part covers.
        - mentions: every candidate issue this part discusses, with evidence quotes, decisions, requirements, open questions and action items found in this part.
        - unmatchedWork: concrete work discussed in this part that matches no candidate issue.
        - tasks: every task in this part, categorized, with its quote from this part.
        Another step merges the notes of all parts, so do not speculate about what other parts contain.
        """
    }

    static func reduce(session: MeetingSession, issues: [LinearIssue], notes: [ChunkNotesOutput], names: SpeakerNames, previousTaskTitles: [String] = []) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let notesJSON = notes.enumerated().map { index, note in
            let json = (try? encoder.encode(note)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
            return "<part_notes index=\"\(index + 1)\">\n\(json)\n</part_notes>"
        }.joined(separator: "\n")

        return """
        \(meetingBlock(session: session, names: names))

        \(issuesBlock(issues, emptyNote: noMentionsNote))

        The transcript was split into \(notes.count) consecutive parts and each part was read separately. Here are the notes from every part, in order:

        \(notesJSON)

        Merge these notes into the final result:
        - summary: 3 to 6 sentences on the whole meeting and where it landed.
        - decisions: meeting-level decisions. If a later part revises an earlier decision, keep only the final state.
        - taskContexts: one entry per discussed issue, merged across parts and deduplicated, most relevant first. relevance reflects the whole meeting. summary: 1 to 3 sentences on what the meeting means for this issue. quotes: the 1 to 3 most telling evidence quotes.
        - newTaskSuggestions: up to 5, merged from unmatchedWork, without duplicates of each other or of the discussed issues.
        - tasks: merged from the parts' tasks. One entry per task across the whole meeting (overlapping parts repeat some); keep the clearest quote.\(previousTasksBlock(previousTaskTitles))
        """
    }
}
