//
//  ProcessingViewTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

@MainActor
final class ProcessingViewTests: XCTestCase {
    func testNotionStepNamesTheDatabase() {
        XCTAssertEqual(ProcessingView.notionSubtitle(databaseTitle: "Sprint Görevleri"), "Sprint Görevleri · yazılıyor")
        XCTAssertEqual(ProcessingView.notionSubtitle(databaseTitle: "  Tasks "), "Tasks · yazılıyor")
        XCTAssertEqual(ProcessingView.notionSubtitle(databaseTitle: nil), "Ekibin veritabanına yazılıyor")
        XCTAssertEqual(ProcessingView.notionSubtitle(databaseTitle: ""), "Ekibin veritabanına yazılıyor")
    }

    func testMetaLine() {
        XCTAssertEqual(ProcessingView.meta(duration: 42 * 60, lines: 318), "42 dk · 318 satır transkript")
        XCTAssertEqual(ProcessingView.meta(duration: 42 * 60, lines: 0), "42 dk")
    }
}
