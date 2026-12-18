//
//  NotchShapeTests.swift
//  QullaqTests
//

import SwiftUI
import XCTest
@testable import Qullaq

final class NotchShapeTests: XCTestCase {
    /// A closed notch: 200 × 32 body, 10 pt ears, 12 pt bottom corners → 220 × 32 rect.
    private let rect = CGRect(x: 0, y: 0, width: 220, height: 32)
    private let shape = QNotchShape(bottomRadius: 12, earRadius: 10)

    func testBodyIsInsetByTheEars() {
        XCTAssertEqual(shape.bodyRect(in: rect), CGRect(x: 10, y: 0, width: 200, height: 32))
    }

    func testBodyIsFilled() {
        let path = shape.path(in: rect)
        XCTAssertTrue(path.contains(CGPoint(x: 110, y: 16)))
        XCTAssertTrue(path.contains(CGPoint(x: 11, y: 16)), "left edge of the body")
        XCTAssertTrue(path.contains(CGPoint(x: 209, y: 16)), "right edge of the body")
    }

    func testEarsAreConcaveFilletsOutsideTheBody() {
        let path = shape.path(in: rect)
        // Next to the body at the top: filled (the fillet meets the menu bar).
        XCTAssertTrue(path.contains(CGPoint(x: 9, y: 0.5)))
        XCTAssertTrue(path.contains(CGPoint(x: 211, y: 0.5)))
        // Toward the fillet's centre (outer bottom corner of the ear box): empty.
        XCTAssertFalse(path.contains(CGPoint(x: 1, y: 9)))
        XCTAssertFalse(path.contains(CGPoint(x: 219, y: 9)))
        // Below the ears: empty.
        XCTAssertFalse(path.contains(CGPoint(x: 5, y: 20)))
        XCTAssertFalse(path.contains(CGPoint(x: 215, y: 20)))
    }

    func testBottomCornersAreRounded() {
        let path = shape.path(in: rect)
        XCTAssertFalse(path.contains(CGPoint(x: 10.5, y: 31.5)))
        XCTAssertFalse(path.contains(CGPoint(x: 209.5, y: 31.5)))
        XCTAssertTrue(path.contains(CGPoint(x: 110, y: 31.5)))
    }

    func testPathStaysInsideItsRect() {
        let bounds = shape.path(in: rect).boundingRect
        XCTAssertEqual(bounds.minX, 0, accuracy: 0.001)
        XCTAssertEqual(bounds.maxX, 220, accuracy: 0.001)
        XCTAssertEqual(bounds.minY, 0, accuracy: 0.001)
        XCTAssertEqual(bounds.maxY, 32, accuracy: 0.001)
    }

    func testDegenerateRectsDoNotCrash() {
        XCTAssertTrue(shape.path(in: .zero).isEmpty)
        XCTAssertTrue(shape.path(in: CGRect(x: 0, y: 0, width: 15, height: 32)).isEmpty, "narrower than both ears")
        XCTAssertFalse(QNotchShape(bottomRadius: 40).path(in: CGRect(x: 0, y: 0, width: 60, height: 20)).isEmpty, "radii clamp")
    }
}
