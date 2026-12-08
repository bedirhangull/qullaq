//
//  WhisperEngine.swift
//  Qullaq
//
//  Local Whisper (WhisperKit / Core ML). Audio never leaves the Mac.
//

import Foundation
import OSLog
import WhisperKit

struct WhisperPiece: Sendable, Hashable {
    /// Seconds relative to the start of the transcribed chunk.
    var start: TimeInterval
    var end: TimeInterval
    var text: String
}

actor WhisperEngine {
    private static let logger = Logger(subsystem: "com.qullaq.app", category: "Whisper")
    let modelName: String
    private let pipe: WhisperKit

    init(pipe: WhisperKit, modelName: String) {
        self.pipe = pipe
        self.modelName = modelName
    }

    /// Transcribes 16 kHz mono samples. `language` nil = detect per chunk (not used live: per-chunk
    /// detection picks English on noise, see HallucinationFilter).
    /// `prompt` biases spelling of names and jargon (attendees, issue titles).
    /// Callers should not overlap calls; LiveTranscriber runs one at a time.
    func transcribe(_ samples: [Float], language: String?, prompt: String?) async throws -> [WhisperPiece] {
        guard samples.count >= 1_600 else { return [] }  // < 0.1 s

        var options = DecodingOptions(
            verbose: false,
            task: .transcribe,
            language: language,
            temperature: 0,
            temperatureFallbackCount: 3,
            usePrefillPrompt: true,
            detectLanguage: language == nil,
            skipSpecialTokens: true,
            withoutTimestamps: false,
            wordTimestamps: false,
            // Whisper's own thresholds, explicit: below -1.0 mean log-probability (or -1.5 on the
            // first token) or above 2.4 compression WhisperKit retries at a higher temperature,
            // and HallucinationFilter drops what is still unsure after that. WhisperKit does not
            // compute the no-speech probability (always 0), so noSpeechThreshold never fires.
            compressionRatioThreshold: HallucinationFilter.compressionRatioThreshold,
            logProbThreshold: HallucinationFilter.logProbThreshold,
            firstTokenLogProbThreshold: -1.5,
            noSpeechThreshold: 0.6,
            chunkingStrategy: samples.count > 30 * 16_000 ? .vad : nil
        )

        if let prompt, !prompt.isEmpty, let tokenizer = pipe.tokenizer {
            let tokens = tokenizer.encode(text: " " + prompt.trimmingCharacters(in: .whitespacesAndNewlines))
                .filter { $0 < tokenizer.specialTokens.specialTokenBegin }
            // Whisper's prompt window is ~224 tokens; keep the end.
            options.promptTokens = Array(tokens.suffix(200))
        }

        let results = try await pipe.transcribe(audioArray: samples, decodeOptions: options)
        let duration = Double(samples.count) / 16_000

        var pieces: [WhisperPiece] = []
        for result in results {
            if result.segments.isEmpty {
                let text = Self.clean(result.text)
                if !HallucinationFilter.isHallucination(text, noSpeechProb: nil, language: language) {
                    pieces.append(WhisperPiece(start: 0, end: duration, text: text))
                }
                continue
            }
            for segment in result.segments {
                let text = Self.clean(segment.text)
                let confidence = HallucinationFilter.Confidence(
                    avgLogprob: segment.avgLogprob,
                    compressionRatio: segment.compressionRatio,
                    temperature: segment.temperature
                )
                guard !HallucinationFilter.isHallucination(
                    text, noSpeechProb: segment.noSpeechProb, confidence: confidence, language: language
                ) else {
                    Self.logger.info("Dropped as hallucination: \(text.count) chars, logprob \(segment.avgLogprob, format: .fixed(precision: 2)), compression \(segment.compressionRatio, format: .fixed(precision: 2)), temperature \(segment.temperature, format: .fixed(precision: 1))")
                    continue
                }
                let start = max(0, Double(segment.start))
                let end = min(duration, max(start, Double(segment.end)))
                pieces.append(WhisperPiece(start: start, end: end, text: text))
            }
        }
        return pieces
    }

    /// Removes leftover special tokens ("<|tr|>", "<|0.00|>") and extra whitespace.
    static func clean(_ text: String) -> String {
        let withoutTokens = text.replacingOccurrences(of: "<\\|[^|>]*\\|>", with: "", options: .regularExpression)
        return withoutTokens
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
