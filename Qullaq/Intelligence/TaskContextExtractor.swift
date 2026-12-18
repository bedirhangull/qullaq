//
//  TaskContextExtractor.swift
//  Qullaq
//
//  Transcript → Linear task context. The transcript is chunked first; a short
//  meeting is read in one pass, a long one map-reduced (each chunk read on its own,
//  then the notes merged).
//

import Foundation

final class TaskContextExtractor {
    static let maxConcurrentReads = 3
    static let maxNewTaskSuggestions = 5
    static let maxTasks = 40
    static let maxQuoteLength = 200

    private let claude: ClaudeService

    init(claude: ClaudeService) {
        self.claude = claude
    }

    func analyze(
        session: MeetingSession,
        issues: [LinearIssue],
        names: SpeakerNames,
        previousTaskTitles: [String] = [],
        progress: @escaping @MainActor (String) -> Void
    ) async throws -> MeetingAnalysis {
        let chunks = TranscriptChunker.chunks(from: session.segments, names: names)
        guard !chunks.isEmpty else {
            throw TaskContextError.emptyTranscript
        }
        let system = AnalysisPrompts.system(names: names)
        let generatedBy = await claude.activeModelLabel

        let finalData: Data
        if chunks.count == 1 {
            await progress("Claude toplantıyı okuyor…")
            let user = AnalysisPrompts.singlePass(
                session: session, issues: issues, transcript: chunks[0].text, names: names, previousTaskTitles: previousTaskTitles
            )
            finalData = try await claude.completeJSON(system: system, user: user, schema: AnalysisSchemas.finalAnalysis)
        } else {
            await progress("Metin \(chunks.count) parçaya bölündü")
            let notes = try await readChunks(chunks, session: session, issues: issues, names: names, system: system, progress: progress)
            await progress("Bağlam birleştiriliyor…")
            let user = AnalysisPrompts.reduce(
                session: session, issues: relevantIssues(issues, notes: notes), notes: notes, names: names,
                previousTaskTitles: previousTaskTitles
            )
            finalData = try await claude.completeJSON(system: system, user: user, schema: AnalysisSchemas.finalAnalysis)
        }

        return try Self.makeAnalysis(from: finalData, issues: issues, generatedBy: generatedBy)
    }

    // MARK: - Map

    private func readChunks(
        _ chunks: [TranscriptChunk],
        session: MeetingSession,
        issues: [LinearIssue],
        names: SpeakerNames,
        system: String,
        progress: @escaping @MainActor (String) -> Void
    ) async throws -> [ChunkNotesOutput] {
        let total = chunks.count
        let claude = self.claude
        var results = [ChunkNotesOutput?](repeating: nil, count: total)
        var finished = 0

        try await withThrowingTaskGroup(of: (Int, ChunkNotesOutput).self) { group in
            var next = 0
            func enqueue() {
                guard next < total else { return }
                let chunk = chunks[next]
                next += 1
                group.addTask {
                    await progress("Claude parça \(chunk.index + 1)/\(total)'ü okuyor…")
                    let user = AnalysisPrompts.mapChunk(session: session, issues: issues, chunk: chunk, total: total, names: names)
                    let data = try await claude.completeJSON(system: system, user: user, schema: AnalysisSchemas.chunkNotes)
                    do {
                        return (chunk.index, try JSONDecoder().decode(ChunkNotesOutput.self, from: data))
                    } catch {
                        throw TaskContextError.invalidOutput("parça \(chunk.index + 1): \(error.localizedDescription)")
                    }
                }
            }
            for _ in 0..<min(Self.maxConcurrentReads, total) { enqueue() }
            while let (index, notes) = try await group.next() {
                results[index] = notes
                finished += 1
                await progress("Claude \(finished)/\(total) parçayı okudu")
                enqueue()
            }
        }
        return results.compactMap { $0 }
    }

    /// Issues mentioned in any chunk, so the reduce prompt stays small.
    private func relevantIssues(_ issues: [LinearIssue], notes: [ChunkNotesOutput]) -> [LinearIssue] {
        let mentioned = Set(notes.flatMap { note in
            note.mentions.map { $0.issueIdentifier.uppercased() }
                + (note.tasks ?? []).compactMap { $0.linearIssueIdentifier?.uppercased() }
        })
        let filtered = issues.filter { mentioned.contains($0.identifier.uppercased()) }
        return filtered
    }

    // MARK: - Output mapping

    /// Maps Claude's final JSON onto `MeetingAnalysis`, dropping identifiers that are not real candidates.
    static func makeAnalysis(from data: Data, issues: [LinearIssue], generatedBy: String, now: Date = Date()) throws -> MeetingAnalysis {
        let output: FinalAnalysisOutput
        do {
            output = try JSONDecoder().decode(FinalAnalysisOutput.self, from: data)
        } catch {
            throw TaskContextError.invalidOutput(error.localizedDescription)
        }

        var byIdentifier: [String: LinearIssue] = [:]
        for issue in issues { byIdentifier[issue.identifier.uppercased()] = issue }

        var seen = Set<String>()
        var contexts: [TaskContext] = []
        for item in output.taskContexts {
            let key = item.issueIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard let issue = byIdentifier[key], seen.insert(key).inserted else { continue }
            contexts.append(TaskContext(
                issueId: issue.id,
                issueIdentifier: issue.identifier,
                issueTitle: issue.title,
                issueURL: issue.url,
                relevance: Relevance(rawValue: item.relevance.lowercased()) ?? .low,
                summary: item.summary.trimmingCharacters(in: .whitespacesAndNewlines),
                decisions: clean(item.decisions),
                requirements: clean(item.requirements),
                openQuestions: clean(item.openQuestions),
                actionItems: item.actionItems.compactMap { action in
                    let text = action.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return nil }
                    let owner = action.owner?.trimmingCharacters(in: .whitespacesAndNewlines)
                    return ActionItem(text: text, owner: (owner?.isEmpty ?? true) ? nil : owner)
                },
                quotes: item.quotes.compactMap { quote in
                    let text = quote.text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return nil }
                    let timestamp = quote.timestamp?.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
                    return Quote(speaker: quote.speaker, text: text, timestamp: (timestamp?.isEmpty ?? true) ? nil : timestamp)
                },
                postedCommentURL: nil
            ))
        }
        let rank: [Relevance: Int] = [.high: 0, .medium: 1, .low: 2]
        contexts = contexts.enumerated()
            .sorted { lhs, rhs in
                let l = rank[lhs.element.relevance] ?? 3
                let r = rank[rhs.element.relevance] ?? 3
                return l == r ? lhs.offset < rhs.offset : l < r
            }
            .map(\.element)

        var titles = Set<String>()
        let suggestions = output.newTaskSuggestions.compactMap { suggestion -> TaskSuggestion? in
            let title = suggestion.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, titles.insert(title.lowercased()).inserted else { return nil }
            return TaskSuggestion(title: title, description: suggestion.description.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        return MeetingAnalysis(
            summary: output.summary.trimmingCharacters(in: .whitespacesAndNewlines),
            decisions: clean(output.decisions),
            taskContexts: contexts,
            newTaskSuggestions: Array(suggestions.prefix(maxNewTaskSuggestions)),
            tasks: tasks(from: output.tasks ?? [], issues: byIdentifier),
            generatedAt: now,
            generatedBy: generatedBy
        )
    }

    /// Cleans Claude's tasks: unknown categories become "other", invented issue identifiers are
    /// cleared (the task stays), quotes are capped, duplicate titles dropped.
    static func tasks(from output: [TaskOutput], issues byIdentifier: [String: LinearIssue]) -> [MeetingTask] {
        var titles = Set<String>()
        var result: [MeetingTask] = []
        for item in output {
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, titles.insert(AnalysisCarryOver.normalizedTitle(title)).inserted else { continue }
            let owner = item.owner?.trimmingCharacters(in: .whitespacesAndNewlines)
            let issue = item.linearIssueIdentifier.flatMap {
                byIdentifier[$0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()]
            }
            let quote: Quote? = item.quote.flatMap { quote in
                let text = quote.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return nil }
                let timestamp = quote.timestamp?.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
                return Quote(
                    speaker: quote.speaker,
                    text: truncated(text, to: maxQuoteLength),
                    timestamp: (timestamp?.isEmpty ?? true) ? nil : timestamp
                )
            }
            result.append(MeetingTask(
                title: title,
                category: TaskCategory(rawValue: item.category.lowercased()) ?? .other,
                owner: (owner?.isEmpty ?? true) ? nil : owner,
                quote: quote,
                linearIssueIdentifier: issue?.identifier,
                linearIssueURL: issue?.url
            ))
            if result.count == maxTasks { break }
        }
        return result
    }

    /// At most `limit` characters, ending in "…" when cut.
    static func truncated(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit - 1)).trimmingCharacters(in: .whitespaces) + "…"
    }

    private static func clean(_ items: [String]) -> [String] {
        items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

enum TaskContextError: LocalizedError, Equatable {
    case emptyTranscript
    case invalidOutput(String)

    var errorDescription: String? {
        switch self {
        case .emptyTranscript: return "Transkript boş: analiz edilecek konuşma yok."
        case .invalidOutput(let detail): return "Claude'un çıktısı okunamadı (\(detail))."
        }
    }
}
