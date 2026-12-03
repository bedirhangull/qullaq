//
//  StatusItemTests.swift
//  QullaqTests
//

import AppKit
import XCTest
@testable import Qullaq

@MainActor
final class StatusItemTests: XCTestCase {
    func testEarIconIsFullColorNotTemplate() throws {
        let image = StatusItemController.earImage(alpha: 1)
        XCTAssertFalse(image.isTemplate, "the ear keeps its violet in the menu bar")
        XCTAssertEqual(image.size.height, 15, "10 rows × 1.5 pt fits the 22 pt menu bar")

        let color = try XCTUnwrap(Q.statusIcon.usingColorSpace(.sRGB))
        XCTAssertEqual(Int((color.redComponent * 255).rounded()), 0x94)
        XCTAssertEqual(Int((color.greenComponent * 255).rounded()), 0x18)
        XCTAssertEqual(Int((color.blueComponent * 255).rounded()), 0xED)
    }

    func testNoStatusItemMeansNoClickIsSwallowed() {
        if StatusItemController.current == nil {
            XCTAssertFalse(StatusItemController.owns(nil))
        }
    }
}
