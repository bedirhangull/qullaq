//
//  TranscriptMerger.swift
//  Qullaq
//
//  Puts the two sources' segments on one timeline: drops microphone segments that are only
//  the speakers' echo of what the other side just said, and orders overlapping turns by time.
//  Pure functions, so the rules are unit-tested without audio.
//

import Foundation

enum TranscriptMerger {
    /// How far apart (seconds) an echo and its original may be. Covers acoustic delay, the
    /// echo canceller's latency and Whisper's segment-boundary error.
    static let echoWindow: TimeInterval = 1.5
    /// Share of the microphone segment's words that must appear in the other side's speech.
    static let echoContainment = 0.6
    /// Shorter microphone segments ("evet", "tamam") are kept: both people say these.
    static let echoMinWords = 3
    /// Fuzzy match: share of the mic segment's character trigrams (Turkish-folded, words joined
    /// without spaces) found in the other side's speech. Whisper writes the same audio differently
    /// on the two lanes ("Üç DS" / "3DS", "iOS'ta" / "iOS da", "üretebildim" / "ürettim"), which
    /// pushes word containment down to 0.43–0.55 for a real echo; trigrams stay at 0.80–0.81.
    /// Different sentences on the same topic, and short replies, stay at or below 0.42 (fixtures in
    /// TranscriptMergerTests), so 0.6 leaves about 0.2 on both sides.
    static let echoTrigramContainment = 0.6
    /// The fuzzy match needs this many letters, so short replies never match by accident.
    static let echoMinLetters = 12

    /// Echo removal followed by time ordering. Idempotent.
    static func merge(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        ordered(droppingEcho(segments))
    }

    /// Stable time order: start, then end, then the order Whisper produced them in.
    static func ordered(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        segments.enumerated()
            .sorted { lhs, rhs in
                if lhs.element.start != rhs.element.start { return lhs.element.start < rhs.element.start }
                if lhs.element.end != rhs.element.end { return lhs.element.end < rhs.element.end }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// Removes `.me` segments whose words mostly repeat `.them` speech from around the same time.
    static func droppingEcho(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        let others = segments.filter { $0.source == .them }.sorted { $0.start < $1.start }
        guard !others.isEmpty else { return segments }
        let otherTokens = others.map { tokens($0.text) }
        // Segments are short (≤ 8 s live, see ChunkTiming) so a segment can't reach back further than this.
        let longest = others.map { $0.end - $0.start }.max() ?? 0

        return segments.filter { segment in
            guard segment.source == .me else { return true }
            let mine = tokens(segment.text)
            guard mine.count >= echoMinWords else { return true }

            let from = segment.start - echoWindow - longest
            let to = segment.end + echoWindow
            var nearby: [String] = []
            var index = firstIndex(in: others, startingAtOrAfter: from)
            while index < others.count, others[index].start <= to {
                let other = others[index]
                if other.end >= segment.start - echoWindow {
                    nearby += otherTokens[index]
                }
                index += 1
            }
            guard !nearby.isEmpty else { return true }
            return !isEcho(mine, of: nearby)
        }
    }

    /// Word containment (exact repeats) or trigram containment (the same sentence written
    /// differently by Whisper) against the other side's speech from around the same time.
    static func isEcho(_ mine: [String], of nearby: [String]) -> Bool {
        if containment(of: mine, in: nearby) >= echoContainment { return true }
        guard mine.joined().count >= echoMinLetters else { return false }
        return trigramContainment(of: mine, in: nearby) >= echoTrigramContainment
    }

    /// Share of `words`' character trigrams found in `pool`'s, counting repeats. Both sides are
    /// joined without spaces first, so suffixes Whisper splits off or attaches still match.
    static func trigramContainment(of words: [String], in pool: [String]) -> Double {
        let mine = trigrams(words.joined())
        guard !mine.isEmpty else { return 0 }
        var available: [String: Int] = [:]
        for gram in trigrams(pool.joined()) { available[gram, default: 0] += 1 }
        var hits = 0
        for gram in mine {
            if let count = available[gram], count > 0 {
                hits += 1
                available[gram] = count - 1
            }
        }
        return Double(hits) / Double(mine.count)
    }

    static func trigrams(_ text: String) -> [String] {
        let characters = Array(text)
        guard characters.count >= 3 else { return [] }
        return (0...(characters.count - 3)).map { String(characters[$0..<($0 + 3)]) }
    }

    /// Share of `words` found in `pool`, counting repeats (multiset intersection).
    static func containment(of words: [String], in pool: [String]) -> Double {
        guard !words.isEmpty else { return 0 }
        var available: [String: Int] = [:]
        for word in pool { available[word, default: 0] += 1 }
        var hits = 0
        for word in words {
            if let count = available[word], count > 0 {
                hits += 1
                available[word] = count - 1
            }
        }
        return Double(hits) / Double(words.count)
    }

    /// Lowercased words without punctuation or diacritics ("Şimdi," → "simdi", "ekranı" → "ekrani").
    static func tokens(_ text: String) -> [String] {
        let turkish = Locale(identifier: "tr_TR")
        // Dotless ı is a letter, not a diacritic, so folding alone keeps it; Whisper writes both.
        return text.lowercased(with: turkish)
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: turkish)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func firstIndex(in sorted: [TranscriptSegment], startingAtOrAfter time: TimeInterval) -> Int {
        var low = 0
        var high = sorted.count
        while low < high {
            let mid = (low + high) / 2
            if sorted[mid].start < time { low = mid + 1 } else { high = mid }
        }
        return low
    }
}
