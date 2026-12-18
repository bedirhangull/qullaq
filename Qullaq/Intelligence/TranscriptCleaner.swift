//
//  TranscriptCleaner.swift
//  Qullaq
//
//  The post-session correction pass: Claude fixes speech-to-text mistakes (misheard names,
//  issue identifiers, jargon, punctuation) without changing what was said. Claude returns
//  only the segments it changed, by short id; speakers and times never leave the app, and
//  every edit is checked here before it replaces the original text.
//

import Foundation
import os.log

private let cleanupLogger = Logger(subsystem: "com.qullaq.app", category: "Cleanup")

/// Names and terms Whisper likely misheard: attendees, the user, Linear issues.
struct CleanupDictionary: Hashable, Sendable {
    var people: [String]
    var terms: [String]
    /// Issue identifiers ("HRP-684") an edit may introduce.
    var identifiers: [String]

    init(people: [String], issues: [LinearIssue], extraTerms: [String] = []) {
        var seenPeople = Set<String>()
        self.people = people
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seenPeople.insert($0.lowercased()).inserted }
        var seenTerms = Set<String>()
        let issueTerms = issues.map { "\($0.identifier) \($0.title)" }
        let projects = issues.compactMap(\.projectName)
        self.terms = (issueTerms + projects + extraTerms)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seenTerms.insert($0.lowercased()).inserted }
        self.identifiers = issues.map(\.identifier)
    }
}

struct CleanupEdit: Codable, Hashable, Sendable {
    var id: String
    var text: String
}

struct CleanupOutput: Codable, Hashable, Sendable {
    var edits: [CleanupEdit]
}

/// One request's worth of segments, with the short ids used in the prompt.
struct CleanupBatch: Hashable, Sendable {
    var ids: [String]
    var segments: [TranscriptSegment]
}

struct CleanupResult: Sendable {
    var segments: [TranscriptSegment]
    var applied: Int
    var rejected: Int
}

enum TranscriptCleaner {
    static let maxConcurrentBatches = 3
    /// Words per request. Output is edits only, so batches can be larger than the analysis chunks.
    static let wordsPerBatch = 1_800

    // MARK: - Batching

    /// Splits at segment boundaries; ids are "s<index>" over the whole transcript.
    static func batches(_ segments: [TranscriptSegment], wordsPerBatch: Int = wordsPerBatch) -> [CleanupBatch] {
        var result: [CleanupBatch] = []
        var current = CleanupBatch(ids: [], segments: [])
        var words = 0
        for (index, segment) in segments.enumerated() {
            let count = segment.text.split(whereSeparator: \.isWhitespace).count
            if !current.segments.isEmpty, words + count > wordsPerBatch {
                result.append(current)
                current = CleanupBatch(ids: [], segments: [])
                words = 0
            }
            current.ids.append("s\(index)")
            current.segments.append(segment)
            words += count
        }
        if !current.segments.isEmpty { result.append(current) }
        return result
    }

    // MARK: - Prompt

    static let schema: [String: Any] = AnalysisSchemas.object([
        "edits": AnalysisSchemas.array(AnalysisSchemas.object([
            "id": AnalysisSchemas.string,
            "text": AnalysisSchemas.string,
        ])),
    ])

    static func system(names: SpeakerNames) -> String {
        """
        You proofread a meeting transcript produced by local speech-to-text (Whisper). Fix recognition errors only, so the text says what the speaker actually said.

        Lines look like "<id> [mm:ss] Speaker: text". "\(names.me)" is the user's microphone, "\(names.them)" is the other side of an online call.

        Fix:
        - Misheard names, product names, jargon and issue identifiers. Prefer the spellings in the dictionary when the sound matches; identifiers are written like "HRP-684".
        - Obvious word-level mishearings that the surrounding sentence makes clear.
        - Punctuation and capitalization.

        Never:
        - Rephrase, summarize, shorten, translate, reorder or complete sentences. Keep filler words and false starts.
        - Change numbers, dates, amounts or negations.
        - Move text between lines, merge or split lines, or change speakers.
        - Add content that is not in the line.

        Output: only the lines you changed, as {"id", "text"} with the full corrected text of that line. Leave unchanged lines out. If nothing needs fixing, return an empty list.
        """
    }

    static func user(batch: CleanupBatch, dictionary: CleanupDictionary, names: SpeakerNames) -> String {
        var parts: [String] = []
        parts.append("<dictionary>")
        if !dictionary.people.isEmpty {
            parts.append("Kişiler: \(dictionary.people.joined(separator: ", "))")
        }
        if !dictionary.terms.isEmpty {
            parts.append("Terimler ve Linear görevleri:")
            parts.append(contentsOf: dictionary.terms.prefix(80).map { "- \($0)" })
        }
        parts.append("</dictionary>")
        parts.append("")
        parts.append("<transcript>")
        for (id, segment) in zip(batch.ids, batch.segments) {
            parts.append("\(id) [\(TranscriptTime.format(segment.start))] \(names.name(for: segment.source)): \(segment.text)")
        }
        parts.append("</transcript>")
        return parts.joined(separator: "\n")
    }

    // MARK: - Running

    struct Outcome: Sendable {
        var result: CleanupResult
        var batchCount: Int
        var failedBatches: Int
    }

    /// Sends every batch (≤3 at a time) and applies the edits that pass validation. A failed batch
    /// keeps its original text; the pass as a whole never throws.
    static func run(
        segments: [TranscriptSegment],
        dictionary: CleanupDictionary,
        names: SpeakerNames,
        claude: ClaudeService,
        model: String,
        effort: String,
        progress: @escaping @MainActor (String) -> Void
    ) async -> Outcome {
        let batches = batches(segments)
        guard !batches.isEmpty else {
            return Outcome(result: CleanupResult(segments: segments, applied: 0, rejected: 0), batchCount: 0, failedBatches: 0)
        }
        let system = system(names: names)
        let total = batches.count
        var edits: [CleanupEdit] = []
        var failed = 0
        var finished = 0

        await withTaskGroup(of: [CleanupEdit]?.self) { group in
            var next = 0
            func enqueue() {
                guard next < total else { return }
                let batch = batches[next]
                next += 1
                group.addTask {
                    let user = user(batch: batch, dictionary: dictionary, names: names)
                    do {
                        let data = try await claude.completeJSON(system: system, user: user, schema: schema, model: model, effort: effort)
                        return try JSONDecoder().decode(CleanupOutput.self, from: data).edits
                    } catch {
                        cleanupLogger.error("Cleanup batch failed: \(error.localizedDescription, privacy: .public)")
                        return nil
                    }
                }
            }
            for _ in 0..<min(maxConcurrentBatches, total) { enqueue() }
            while let batchEdits = await group.next() {
                if let batchEdits { edits += batchEdits } else { failed += 1 }
                finished += 1
                await progress(total > 1 ? "Metin düzeltiliyor (\(finished)/\(total))…" : "Metin düzeltiliyor…")
                enqueue()
            }
        }
        let result = apply(edits, to: segments, dictionary: dictionary)
        return Outcome(result: result, batchCount: total, failedBatches: failed)
    }

    // MARK: - Applying edits

    /// Replaces the text of edited segments in `segments` (ids "s<index>"), keeping source, times
    /// and ids. Edits that fail `isSafe` or point at unknown ids are dropped.
    static func apply(_ edits: [CleanupEdit], to segments: [TranscriptSegment], dictionary: CleanupDictionary) -> CleanupResult {
        var result = segments
        var applied = 0
        var rejected = 0
        var seen = Set<Int>()
        for edit in edits {
            let id = edit.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard id.hasPrefix("s"), let index = Int(id.dropFirst()), result.indices.contains(index),
                  seen.insert(index).inserted else {
                rejected += 1
                continue
            }
            let original = segments[index].text
            let text = edit.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard text != original.trimmingCharacters(in: .whitespacesAndNewlines) else { continue }
            guard isSafe(original: original, edited: text, allowedIdentifiers: dictionary.identifiers) else {
                rejected += 1
                continue
            }
            result[index].text = text
            applied += 1
        }
        return CleanupResult(segments: result, applied: applied, rejected: rejected)
    }

    /// Guards against an edit that changes meaning instead of fixing recognition:
    /// - not empty, length within 0.6×–1.6× (or ±15 characters for short lines),
    /// - the same digit groups (numbers, dates, amounts),
    /// - identifiers kept, and new ones only from the dictionary,
    /// - at least half of a 4+ word line's words still there.
    static func isSafe(original: String, edited: String, allowedIdentifiers: [String]) -> Bool {
        let source = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !edited.isEmpty, !source.isEmpty else { return false }

        let ratio = Double(edited.count) / Double(source.count)
        let closeInSize = abs(edited.count - source.count) <= 15
        guard closeInSize || (0.6...1.6).contains(ratio) else { return false }

        guard digitGroups(source) == digitGroups(edited) else { return false }

        let allowed = Set(allowedIdentifiers.map { $0.uppercased() })
        let keys = Set(allowed.compactMap { $0.split(separator: "-").first.map(String.init) })
        let before = Set(identifiers(in: source, teamKeys: keys))
        let after = Set(identifiers(in: edited, teamKeys: keys))
        guard before.isSubset(of: after), after.subtracting(before).isSubset(of: allowed) else { return false }

        let words = TranscriptMerger.tokens(source)
        if words.count >= 4 {
            guard TranscriptMerger.containment(of: words, in: TranscriptMerger.tokens(edited)) >= 0.5 else { return false }
        }
        return true
    }

    static func digitGroups(_ text: String) -> [String] {
        matches(of: #"\d+"#, in: text).sorted()
    }

    /// Issue identifiers in `text`, normalized: "HRP-684" always counts; "hrp 684" / "HRP 684"
    /// only for a known team key, so "saat 15" is not read as an identifier.
    static func identifiers(in text: String, teamKeys: Set<String>) -> [String] {
        matches(of: #"\b[A-Za-z]{2,10}[- ]\d{1,6}\b"#, in: text).compactMap { match in
            let hyphenated = match.contains("-")
            let parts = match.split(whereSeparator: { $0 == "-" || $0 == " " })
            guard parts.count == 2 else { return nil }
            let key = parts[0].uppercased()
            guard hyphenated || teamKeys.contains(key) else { return nil }
            return "\(key)-\(parts[1])"
        }
    }

    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }
}
