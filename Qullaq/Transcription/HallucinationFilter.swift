//
//  HallucinationFilter.swift
//  Qullaq
//
//  Whisper invents text on silence and noise — in Turkish famously
//  "Altyazı M.K." and "İzlediğiniz için teşekkürler". Drop those.
//

import Foundation

enum HallucinationFilter {
    /// Phrases Whisper produces from subtitle-heavy training data, not from speech.
    static let knownPhrases: [String] = [
        "Altyazı M.K.",
        "Altyazı: M.K.",
        "Alt yazı M.K.",
        "M.K.",
        "İzlediğiniz için teşekkürler",
        "İzlediğiniz için teşekkür ederim",
        "İzlediğiniz için teşekkür ederiz",
        "Abone olmayı unutmayın",
        "Kanalıma abone olmayı unutmayın",
        "Beğenmeyi ve abone olmayı unutmayın",
        "Bir sonraki videoda görüşmek üzere",
        "Amara.org topluluğu tarafından altyazılandı",
        "Thank you for watching",
        "Thanks for watching",
        "Thank you so much for watching",
        "Please subscribe",
        "Subscribe to my channel",
        "Like and subscribe",
        "Subtitles by the Amara.org community",
    ]

    private static let normalizedPhrases: [String] = knownPhrases.map(normalize)

    /// True when `text` should not reach the transcript.
    static func isHallucination(_ text: String, noSpeechProb: Float?) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }

        if let noSpeechProb, noSpeechProb > 0.9 { return true }

        // Only punctuation / symbols ("...", "♪", "-").
        let ignorable = CharacterSet.punctuationCharacters.union(.symbols).union(.whitespacesAndNewlines)
        if trimmed.unicodeScalars.allSatisfy({ ignorable.contains($0) }) { return true }

        // Sound-event captions: "[Müzik]", "(music)", "*laughs*", "♪ la la ♪".
        if isWrapped(trimmed, "[", "]") || isWrapped(trimmed, "(", ")") || isWrapped(trimmed, "*", "*") || isWrapped(trimmed, "♪", "♪") {
            return true
        }

        let normalized = normalize(trimmed)
        if normalized.isEmpty { return true }
        let padded = " \(normalized) "
        for phrase in normalizedPhrases where !phrase.isEmpty {
            if normalized == phrase { return true }
            // The phrase as whole words with a little noise around it ("altyazı mk teşekkürler").
            if padded.contains(" \(phrase) "), normalized.count <= phrase.count + 12 { return true }
        }

        return isRepetitionLoop(normalized)
    }

    /// Lowercased (Turkish rules), diacritics folded, punctuation removed, spaces collapsed.
    static func normalize(_ text: String) -> String {
        let lowered = text.lowercased(with: Locale(identifier: "tr_TR"))
        let folded = lowered
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "tr_TR"))
            .replacingOccurrences(of: "ı", with: "i")
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : " "
        }
        return String(scalars)
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
    }

    /// "evet evet evet evet evet evet evet evet evet" — a decoder stuck in a loop.
    static func isRepetitionLoop(_ normalized: String) -> Bool {
        let words = normalized.split(separator: " ")
        guard words.count >= 8 else { return false }
        var counts: [Substring: Int] = [:]
        for word in words { counts[word, default: 0] += 1 }
        let top = counts.values.max() ?? 0
        return Double(top) / Double(words.count) >= 0.7
    }

    private static func isWrapped(_ text: String, _ open: String, _ close: String) -> Bool {
        text.count >= 2 && text.hasPrefix(open) && text.hasSuffix(close)
    }
}
