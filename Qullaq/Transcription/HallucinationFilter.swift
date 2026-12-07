//
//  HallucinationFilter.swift
//  Qullaq
//
//  Whisper invents text on silence and noise — in Turkish famously
//  "Altyazı M.K." and "İzlediğiniz için teşekkürler". Drop those.
//
//  2026-12-07: the mic lane of room recordings also got whole English sentences nobody said
//  ("Mr Trevane, my friends Patrick and Theresa will be joining us here today.", "So, we have
//  your card on 5." twice). Causes: the language was "auto", so Whisper re-detected it on every
//  chunk and picked English on noise; and WhisperKit never computes the no-speech probability
//  (TextDecoder sets it to 0, "TODO"), so neither its noSpeechThreshold nor the check here ever
//  fired. The language is now locked (AppSettings.whisperLanguage), low-confidence segments are
//  dropped by log-probability and compression ratio, and English filler is dropped from a
//  Turkish transcript.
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

    /// Whisper's own decoding scores for a segment.
    struct Confidence: Equatable {
        /// Mean token log-probability.
        var avgLogprob: Float
        /// gzip ratio of the text; high means repetitive.
        var compressionRatio: Float
        /// Temperature of the accepted decode: above 0 means greedy decoding failed the
        /// confidence checks and WhisperKit fell back to sampling.
        var temperature: Float
    }

    /// Whisper's thresholds (also WhisperKit's defaults): below this mean log-probability the
    /// model is guessing; above this compression ratio the text repeats itself.
    static let logProbThreshold: Float = -1.0
    static let compressionRatioThreshold: Float = 2.4

    /// True when `text` should not reach the transcript. `language` is the locked transcription
    /// language ("tr", "en"); nil skips the language check.
    static func isHallucination(
        _ text: String,
        noSpeechProb: Float?,
        confidence: Confidence? = nil,
        language: String? = nil
    ) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }

        // WhisperKit reports 0 today; kept for when it computes the real value.
        if let noSpeechProb, noSpeechProb > 0.9 { return true }

        if let confidence, isLowConfidence(confidence) { return true }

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

        if language == "tr", isEnglishFiller(trimmed) { return true }

        return isRepetitionLoop(normalized)
    }

    /// Repetitive text, or text Whisper was still unsure of after falling back from greedy
    /// decoding (every attempt below the log-probability threshold). A confident greedy decode
    /// (temperature 0) is never dropped here, so clear short replies survive.
    static func isLowConfidence(_ confidence: Confidence) -> Bool {
        if confidence.compressionRatio > compressionRatioThreshold { return true }
        return confidence.temperature > 0 && confidence.avgLogprob < logProbThreshold
    }

    /// English function words. A Turkish meeting borrows English nouns and verbs ("deploy",
    /// "review", "sprint"), rarely its grammar words.
    static let englishFunctionWords: Set<String> = [
        "a", "an", "the", "and", "or", "but", "so", "if", "then", "that", "this", "these", "those",
        "i", "you", "he", "she", "it", "we", "they", "me", "him", "her", "us", "them",
        "my", "your", "his", "its", "our", "their", "mr", "mrs", "ms",
        "is", "are", "was", "were", "be", "been", "being", "am", "will", "would", "shall", "should",
        "can", "could", "may", "might", "must", "have", "has", "had", "do", "does", "did", "won",
        "not", "no", "to", "of", "in", "on", "at", "for", "with", "from", "by", "about", "as",
        "here", "there", "what", "which", "who", "when", "where", "how", "why", "all", "just",
    ]

    /// An English sentence in a Turkish transcript, made of English grammar words: at least four
    /// words, no Turkish letters, at least half of them English function words. "So, we have
    /// your card on 5." (5 of 6); an English product sentence ("Let's ship the Linear
    /// integration this week", 2 of 8) and short replies ("evet", "tamam", "OK") stay.
    static func isEnglishFiller(_ text: String) -> Bool {
        if text.rangeOfCharacter(from: CharacterSet(charactersIn: "çğıöşüÇĞİÖŞÜ")) != nil { return false }
        let words = text.lowercased(with: Locale(identifier: "en_US"))
            .split(whereSeparator: { !$0.isLetter })
            .map(String.init)
            .filter { $0.count > 1 || $0 == "i" || $0 == "a" }
        guard words.count >= 4 else { return false }
        let english = words.filter { englishFunctionWords.contains($0) }.count
        return Double(english) / Double(words.count) >= 0.5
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
