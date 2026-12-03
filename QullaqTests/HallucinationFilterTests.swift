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
}
