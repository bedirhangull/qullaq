//
//  DesignComponentTests.swift
//  QullaqTests
//

import SwiftUI
import XCTest
@testable import Qullaq

final class DesignComponentTests: XCTestCase {
    // MARK: Small helpers

    func testTimerFormat() {
        XCTAssertEqual(QTimerText.format(0).minutes, "00")
        XCTAssertEqual(QTimerText.format(768).minutes, "12")
        XCTAssertEqual(QTimerText.format(768).seconds, "48")
        XCTAssertEqual(QTimerText.format(-5).seconds, "00")
    }

    func testAvatarInitialsUseTurkishCasing() {
        XCTAssertEqual(QAvatar.initials("ilker"), "İ")
        XCTAssertEqual(QAvatar.initials("  sara yılmaz"), "S")
        XCTAssertEqual(QAvatar.initials(""), "?")
    }

    @MainActor
    func testLevelHistorySmoothsAndScrolls() {
        let history = QLevelHistory(count: 4)
        history.push(1)
        XCTAssertEqual(history.values.count, 4)
        XCTAssertEqual(Double(history.values.last ?? 0), QTokens.Motion.waveSmoothing, accuracy: 0.0001, "eased, not jumping to 1")
        history.push(1)
        XCTAssertGreaterThan(history.values[3], history.values[2])
        history.push(5)
        XCTAssertLessThanOrEqual(history.values[3], 1, "clamped")
        history.reset()
        XCTAssertEqual(history.values, [0, 0, 0, 0])
    }
}
