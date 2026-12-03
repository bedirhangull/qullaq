//
//  TranscriptChunker.swift
//  Qullaq
//
//  Step one after a session ends: turn Whisper segments into speaker-merged lines and
//  cut them into overlapping chunks small enough for one focused Claude read each.
//

import Foundation

struct SpeakerNames: Hashable, Sendable {
    var me: String
    var them: String

    func name(for source: TranscriptSource) -> String {
        source == .me ? me : them
    }

    static let `default` = SpeakerNames(me: "Ben", them: "Karşı taraf")
}

struct TranscriptChunk: Hashable, Sendable {
    var index: Int
    var startTime: TimeInterval
    var endTime: TimeInterval
    var text: String
}

/// One speaker turn after merging consecutive segments of the same source.
struct TranscriptLine: Hashable, Sendable {
    var source: TranscriptSource
    var start: TimeInterval
    var end: TimeInterval
    var text: String

    var wordCount: Int { text.split(whereSeparator: \.isWhitespace).count }

    func formatted(names: SpeakerNames) -> String {
        "[\(TranscriptTime.format(start))] \(names.name(for: source)): \(text)"
    }
}

enum TranscriptTime {
    /// "mm:ss", or "h:mm:ss" past the first hour.
    static func format(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}

enum TranscriptChunker {
    /// A merged turn is split once it grows past this many words so timestamps stay useful.
    static let maxWordsPerLine = 150

    static func lines(from segments: [TranscriptSegment]) -> [TranscriptLine] {
        var cleaned: [TranscriptSegment] = []
        for segment in segments {
            var copy = segment
            copy.text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !copy.text.isEmpty { cleaned.append(copy) }
        }
        let sorted = cleaned.sorted { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.source.rawValue < rhs.source.rawValue
        }

        var lines: [TranscriptLine] = []
        for segment in sorted {
            if var last = lines.last, last.source == segment.source, last.wordCount < maxWordsPerLine {
                last.text += " " + segment.text
                last.end = max(last.end, segment.end)
                lines[lines.count - 1] = last
            } else {
                lines.append(TranscriptLine(source: segment.source, start: segment.start, end: segment.end, text: segment.text))
            }
        }
        return lines
    }

    static func chunks(
        from segments: [TranscriptSegment],
        names: SpeakerNames,
        maxWords: Int = 2500,
        overlapLines: Int = 2
    ) -> [TranscriptChunk] {
        let lines = lines(from: segments)
        guard !lines.isEmpty else { return [] }

        let limit = max(1, maxWords)
        let overlap = max(0, overlapLines)
        var groups: [[TranscriptLine]] = []
        var current: [TranscriptLine] = []
        var currentWords = 0
        var freshLines = 0 // lines in `current` that are not overlap carried from the previous chunk

        for line in lines {
            if freshLines > 0, currentWords + line.wordCount > limit {
                groups.append(current)
                let carried = Array(current.suffix(min(overlap, current.count)))
                current = carried
                currentWords = carried.reduce(0) { $0 + $1.wordCount }
                freshLines = 0
            }
            current.append(line)
            currentWords += line.wordCount
            freshLines += 1
        }
        if freshLines > 0 { groups.append(current) }

        return groups.enumerated().map { index, group in
            TranscriptChunk(
                index: index,
                startTime: group.first?.start ?? 0,
                endTime: group.last?.end ?? 0,
                text: group.map { $0.formatted(names: names) }.joined(separator: "\n")
            )
        }
    }
}
