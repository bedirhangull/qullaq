//
//  StatusItemTests.swift
//  QullaqTests
//

import AppKit
import XCTest
@testable import Qullaq

@MainActor
final class StatusItemTests: XCTestCase {
    func testLogoIconIsFullColorNotTemplate() throws {
        let image = StatusItemController.logoImage()
        XCTAssertFalse(image.isTemplate, "the logo keeps its violet in the menu bar")
        XCTAssertEqual(image.size, NSSize(width: 18, height: 18), "9 cells × 2 pt fits the 22 pt menu bar")

        let color = try XCTUnwrap(QTokens.Palette.primaryNS.usingColorSpace(.sRGB))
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
