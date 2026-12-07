//
//  SetupChecklistTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class SetupChecklistTests: XCTestCase {
    private func steps(
        claude: ClaudeService.Status = .ready("claude.ai"),
        whisper: WhisperModelManager.State = .ready,
        calendar: Bool = true,
        linear: Bool = true,
        notion: Bool = true
    ) -> [SetupStep] {
        SetupChecklist.steps(.init(claude: claude, whisper: whisper, calendarAuthorized: calendar,
                                   linearConnected: linear, notionConfigured: notion))
    }

    func testOrderAndOptionalSteps() {
        let all = steps()
        XCTAssertEqual(all.map(\.id), [.claude, .whisper, .calendar, .linear, .notion])
        XCTAssertEqual(all.filter(\.optional).map(\.id), [.linear, .notion])
        XCTAssertEqual(all.map(\.letter), ["C", "W", "T", "L", "N"])
    }

    func testSummaryAndPendingRequired() {
        XCTAssertEqual(SetupChecklist.summary(steps()), "5/5 hazır")
        XCTAssertEqual(SetupChecklist.pendingRequired(steps()), 0)

        let partial = steps(claude: .notLoggedIn, linear: false, notion: false)
        XCTAssertEqual(SetupChecklist.summary(partial), "2/5 hazır")
        XCTAssertEqual(SetupChecklist.pendingRequired(partial), 1, "optional Linear / Notion don't count")
    }

    func testClaudeStates() {
        XCTAssertEqual(SetupChecklist.claudeState(.ready("x")), .done("Bağlı"))
        XCTAssertEqual(SetupChecklist.claudeState(.checking), .working("Kontrol ediliyor"))
        XCTAssertEqual(SetupChecklist.claudeState(.notLoggedIn), .pending(action: "Giriş yap"))
        XCTAssertEqual(SetupChecklist.claudeState(.missingAPIKey), .pending(action: "Anahtar ekle"))
        XCTAssertEqual(SetupChecklist.claudeState(.cliMissing), .failed(message: "Claude Code bulunamadı", action: "Ayarlar"))
    }

    func testHomeTitles() {
        let pending = steps(claude: .notLoggedIn, whisper: .notInstalled, calendar: false, linear: false, notion: false)
        XCTAssertEqual(pending.map(SetupChecklist.homeTitle),
                       ["Claude'a giriş yap", "Whisper modelini indir", "Takvime izin ver", "Linear'ı bağla", "Notion'u bağla"])
        XCTAssertEqual(steps().map(SetupChecklist.homeTitle),
                       ["Claude hazır", "Whisper modeli hazır", "Takvim izni verildi", "Linear bağlı", "Notion bağlı"])
    }

    func testWhisperStates() {
        XCTAssertEqual(SetupChecklist.whisperState(.installed), .done("Hazır"))
        XCTAssertEqual(SetupChecklist.whisperState(.notInstalled), .pending(action: "İndir"))
        XCTAssertEqual(SetupChecklist.whisperState(.downloading(0.416)), .working("İndiriliyor %42"))
        XCTAssertEqual(SetupChecklist.whisperState(.failed("disk dolu")), .failed(message: "disk dolu", action: "Tekrar dene"))
    }
}
