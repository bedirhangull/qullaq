//
//  NotchGeometry.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import CoreGraphics

/// Pure geometry for hit-testing the notch and the opened panel in screen coordinates.
struct NotchGeometry: Sendable {
    let deviceNotchRect: CGRect
    let screenRect: CGRect
    let windowHeight: CGFloat

    var notchScreenRect: CGRect {
        CGRect(
            x: screenRect.midX - deviceNotchRect.width / 2,
            y: screenRect.maxY - deviceNotchRect.height,
            width: deviceNotchRect.width,
            height: deviceNotchRect.height
        )
    }

    /// Screen rect of the closed notch including side activity "ears".
    func closedScreenRect(extraWidth: CGFloat) -> CGRect {
        let rect = notchScreenRect
        return rect.insetBy(dx: -extraWidth / 2, dy: 0)
    }

    func openedScreenRect(for size: CGSize) -> CGRect {
        CGRect(
            x: screenRect.midX - size.width / 2,
            y: screenRect.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    func isPointInNotch(_ point: CGPoint, extraWidth: CGFloat = 0) -> Bool {
        closedScreenRect(extraWidth: extraWidth).insetBy(dx: -10, dy: -5).contains(point)
    }

    func isPointInOpenedPanel(_ point: CGPoint, size: CGSize) -> Bool {
        openedScreenRect(for: size).contains(point)
    }
}
