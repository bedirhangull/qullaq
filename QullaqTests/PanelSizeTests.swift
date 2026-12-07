//
//  PanelSizeTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

@MainActor
final class PanelSizeTests: XCTestCase {
    private let screens: [NotchContent] = [.greeting, .autoStart, .home, .setup, .live, .processing, .session(UUID()), .history, .settings]

    func testPanelsFollowTheSpecWidths() {
        for content in screens {
            let size = NotchViewModel.panelSize(for: content)
            XCTAssertEqual(size.width, content == .greeting || content == .autoStart ? 440 : 520, "\(content)")
        }
        XCTAssertEqual(NotchViewModel.panelSize(for: .greeting), CGSize(width: 440, height: 252))
    }

    func testPanelsFitTheNotchWindow() {
        // The window is 760 pt tall; panels stay at or below 740.
        for content in screens {
            XCTAssertLessThanOrEqual(NotchViewModel.panelSize(for: content).height, 740, "\(content)")
        }
    }
}
