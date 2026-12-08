//
//  HallucinationFilterTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class HallucinationFilterTests: XCTestCase {
    func testKnownTurkishPhrases() {
        XCTAssertTrue(HallucinationFilter.isHallucination("Altyazı M.K.", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination(" altyazı m.k ", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("İzlediğiniz için teşekkürler.", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("Abone olmayı unutmayın!", noSpeechProb: nil))
    }

    func testKnownEnglishPhrases() {
        XCTAssertTrue(HallucinationFilter.isHallucination("Thanks for watching!", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("Thank you for watching.", noSpeechProb: nil))
    }

    func testSoundEventsAndPunctuation() {
        XCTAssertTrue(HallucinationFilter.isHallucination("[Müzik]", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("(music)", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("...", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("♪", noSpeechProb: nil))
        XCTAssertTrue(HallucinationFilter.isHallucination("   ", noSpeechProb: nil))
    }

    func testRepetitionLoop() {
        XCTAssertTrue(HallucinationFilter.isHallucination("evet evet evet evet evet evet evet evet evet", noSpeechProb: nil))
    }

    func testHighNoSpeechProbability() {
        XCTAssertTrue(HallucinationFilter.isHallucination("Tamam.", noSpeechProb: 0.95))
    }

    func testRealSpeechIsKept() {
        XCTAssertFalse(HallucinationFilter.isHallucination("HRP-684 için beklenen cevap alanını cuma günü bitiriyoruz.", noSpeechProb: 0.1))
        XCTAssertFalse(HallucinationFilter.isHallucination("Teşekkürler Sara, toplantıyı burada bitirelim.", noSpeechProb: nil))
        XCTAssertFalse(HallucinationFilter.isHallucination("Let's ship the Linear integration this week.", noSpeechProb: nil))
        XCTAssertFalse(HallucinationFilter.isHallucination("Tamam.", noSpeechProb: 0.3))
        XCTAssertFalse(HallucinationFilter.isHallucination("Evet, evet, bence de.", noSpeechProb: nil))
    }

    // MARK: - 2026-12-07: English sentences on the mic lane of a Turkish room recording

    /// Seen verbatim in test sessions (the language was "auto").
    static let inventedEnglish = [
        "Mr Trevane, my friends Patrick and Theresa will be joining us here today.",
        "So, we have your card on 5.",
        "that won't be necessary if we have your card on 5.",
    ]

    /// Real short Turkish replies and mixed Turkish/English work talk: never dropped.
    static let realTurkish = [
        "evet", "Evet.", "tamam", "Tamam.", "evet tamam", "Hı hı.", "OK.", "Okay.", "Yes.",
        "Tamam, teşekkürler.", "Bu sprint de bitti.", "PR'ı merge ettim, review bekliyor.",
        "Deploy edelim mi?", "Bunu on dakika sonra konuşalım.", "O da bir de bakar.",
        "HRP-684 için beklenen cevap alanını cuma günü bitiriyoruz.",
        "Let's ship the Linear integration this week.",
    ]

    func testInventedEnglishIsDroppedFromATurkishTranscript() {
        for text in Self.inventedEnglish {
            XCTAssertTrue(HallucinationFilter.isHallucination(text, noSpeechProb: 0, language: "tr"), text)
        }
    }

    func testRealTurkishRepliesSurviveTheLanguageCheck() {
        for text in Self.realTurkish {
            XCTAssertFalse(HallucinationFilter.isHallucination(text, noSpeechProb: 0, language: "tr"), text)
        }
    }

    func testEnglishIsKeptWhenTheTranscriptIsEnglish() {
        for text in Self.inventedEnglish {
            XCTAssertFalse(HallucinationFilter.isHallucination(text, noSpeechProb: 0, language: "en"), text)
        }
    }

    func testUnsureDecodeAfterFallbackIsDropped() {
        let unsure = HallucinationFilter.Confidence(avgLogprob: -1.3, compressionRatio: 1.4, temperature: 0.4)
        XCTAssertTrue(HallucinationFilter.isHallucination("Tamam.", noSpeechProb: 0, confidence: unsure, language: "tr"))
    }

    func testConfidentGreedyDecodeOfAShortReplyIsKept() {
        // Even a low score is kept at temperature 0: WhisperKit accepted it without falling back.
        for score: Float in [-0.2, -0.8, -1.2] {
            let greedy = HallucinationFilter.Confidence(avgLogprob: score, compressionRatio: 0.9, temperature: 0)
            for text in ["evet", "tamam", "Evet, evet, bence de."] {
                XCTAssertFalse(HallucinationFilter.isHallucination(text, noSpeechProb: 0, confidence: greedy, language: "tr"), "\(text) \(score)")
            }
        }
        let fellBackButSure = HallucinationFilter.Confidence(avgLogprob: -0.6, compressionRatio: 1.1, temperature: 0.2)
        XCTAssertFalse(HallucinationFilter.isHallucination("evet", noSpeechProb: 0, confidence: fellBackButSure, language: "tr"))
    }

    func testRepetitiveDecodeIsDropped() {
        let repetitive = HallucinationFilter.Confidence(avgLogprob: -0.3, compressionRatio: 3.1, temperature: 0)
        XCTAssertTrue(HallucinationFilter.isHallucination("bir iki bir iki bir iki", noSpeechProb: 0, confidence: repetitive, language: "tr"))
    }

    func testRetiredAutoLanguageLocksToTurkish() {
        XCTAssertEqual(AppSettings.lockedLanguage("auto"), "tr")
        XCTAssertEqual(AppSettings.lockedLanguage(nil), "tr")
        XCTAssertEqual(AppSettings.lockedLanguage("tr"), "tr")
        XCTAssertEqual(AppSettings.lockedLanguage("en"), "en")
    }
}
