//
//  DesignSystemTests.swift
//  QullaqTests
//

import AppKit
import SwiftUI
import XCTest
@testable import Qullaq

final class DesignSystemTests: XCTestCase {
    // MARK: Logo

    func testLogoGridMatchesTheSpec() {
        XCTAssertEqual(QLogoGrid.rows, [
            "XXXXX..",
            "X....X.",
            "X.XX..X",
            "X.XX..X",
            "X.XX..X",
            "X....X.",
            "XXXXX..",
        ])
        // design/qullaq-parts.js PX (0-based in the 7×7 shape, drawn at +1 in the 9×9 grid).
        let px: [(Int, Int)] = [(0,0),(1,0),(2,0),(3,0),(4,0),(0,1),(5,1),(0,2),(2,2),(3,2),(6,2),(0,3),(2,3),(3,3),(6,3),
                                (0,4),(2,4),(3,4),(6,4),(0,5),(5,5),(0,6),(1,6),(2,6),(3,6),(4,6)]
        let expected = Set(px.map { "\($0.0 + 1),\($0.1 + 1)" })
        XCTAssertEqual(Set(QLogoGrid.cells.map { "\($0.x),\($0.y)" }), expected)
        XCTAssertTrue(QLogoGrid.cells.allSatisfy { (1...7).contains($0.x) && (1...7).contains($0.y) }, "one empty cell around the shape")
    }

    func testLogoCellsAreWholePoints() {
        XCTAssertEqual(QLogoGrid.cellSize(for: 18), 2)
        XCTAssertEqual(QLogoGrid.cellSize(for: 36), 4)
        XCTAssertEqual(QLogoGrid.cellSize(for: 72), 8)
        XCTAssertEqual(QLogoGrid.cellSize(for: 20), 2, "snapped down to a whole point")
        XCTAssertEqual(QLogoGrid.cellSize(for: 4), 1)
    }

    func testLogoImageIsFullColorNotTemplate() {
        let image = QLogoGrid.image(size: 18)
        XCTAssertFalse(image.isTemplate)
        XCTAssertEqual(image.size, NSSize(width: 18, height: 18))
    }

    func testPaletteHexValues() {
        let primary = QTokens.Palette.primaryNS.usingColorSpace(.sRGB)!
        XCTAssertEqual(Int((primary.redComponent * 255).rounded()), 0x94)
        XCTAssertEqual(Int((primary.greenComponent * 255).rounded()), 0x18)
        XCTAssertEqual(Int((primary.blueComponent * 255).rounded()), 0xED)
        let surface = QTokens.Palette.surfaceNS.usingColorSpace(.sRGB)!
        XCTAssertEqual(Int((surface.blueComponent * 255).rounded()), 0x0F)
    }

    // MARK: Category colors

    func testOklchConversion() {
        let white = OKLCH.srgb(lightness: 1, chroma: 0, hue: 0)
        XCTAssertEqual(white.r, 1, accuracy: 0.002)
        XCTAssertEqual(white.g, 1, accuracy: 0.002)
        XCTAssertEqual(white.b, 1, accuracy: 0.002)
        let black = OKLCH.srgb(lightness: 0, chroma: 0, hue: 0)
        XCTAssertEqual(black.r, 0, accuracy: 0.002)

        // oklch(0.82 0.11 22) ≈ rgb(255 167 164): a light coral for "Bug".
        let bug = OKLCH.srgb(lightness: 0.82, chroma: 0.11, hue: 22)
        XCTAssertEqual(bug.r * 255, 255, accuracy: 1)
        XCTAssertEqual(bug.g * 255, 167.3, accuracy: 1)
        XCTAssertEqual(bug.b * 255, 163.9, accuracy: 1)
        // oklch(0.82 0.11 255) ≈ rgb(147 199 255).
        let blue = OKLCH.srgb(lightness: 0.82, chroma: 0.11, hue: 255)
        XCTAssertEqual(blue.r * 255, 147.1, accuracy: 1)
        XCTAssertEqual(blue.g * 255, 199.4, accuracy: 1)

        // Hue 255 ("Araştırma") is blue-ish: blue is the largest channel.
        let research = OKLCH.srgb(lightness: 0.82, chroma: 0.11, hue: 255)
        XCTAssertGreaterThan(research.b, research.r)
    }

    func testEveryCategoryHasAColorAndOtherIsNeutral() {
        XCTAssertNil(QTokens.Category.hue(.other))
        for category in TaskCategory.allCases where category != .other {
            XCTAssertNotNil(QTokens.Category.hue(category), category.rawValue)
        }
        XCTAssertEqual(QTokens.Category.hue(.bug), 22)
        XCTAssertEqual(QTokens.Category.hue(.feature), 305)
        XCTAssertEqual(QTokens.Category.hue(.research), 255)
        XCTAssertEqual(QTokens.Category.hue(.followUp), 75)
        XCTAssertEqual(QTokens.Category.hue(.meeting), 340)
    }

    // MARK: Geometry tokens

    func testPanelSizesMatchTheSpec() {
        XCTAssertEqual(QTokens.Panel.welcome, CGSize(width: 440, height: 252))
        XCTAssertEqual(QTokens.Panel.live, CGSize(width: 520, height: 620))
        XCTAssertEqual(QTokens.Panel.processing, CGSize(width: 520, height: 500))
        XCTAssertEqual(QTokens.Panel.detail, CGSize(width: 520, height: 740))
        XCTAssertEqual(QTokens.Panel.history, CGSize(width: 520, height: 560))
        XCTAssertEqual(QTokens.Panel.historyEmpty, CGSize(width: 520, height: 420))
        XCTAssertEqual(QTokens.Panel.settings, CGSize(width: 520, height: 740))
        XCTAssertEqual([QTokens.Panel.Wing.idle, QTokens.Panel.Wing.detected, QTokens.Panel.Wing.recording,
                        QTokens.Panel.Wing.processing, QTokens.Panel.Wing.done], [0, 30, 80, 60, 80])
        for size in [QTokens.Panel.live, QTokens.Panel.detail, QTokens.Panel.settings] {
            XCTAssertLessThanOrEqual(size.height, QTokens.Panel.maxHeight)
        }
    }
}
