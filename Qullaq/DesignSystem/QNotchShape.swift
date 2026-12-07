//
//  QNotchShape.swift
//  Qullaq
//
//  The notch silhouette from design/QullaqPanel.dc.html: a black body hanging from the top
//  edge with rounded bottom corners, plus two concave "ears" (quarter-circle fillets) where the
//  body meets the menu bar. The ears sit outside the body, so the shape's rect is the body
//  width + 2 × `earRadius`.
//

import SwiftUI

struct QNotchShape: Shape {
    /// Bottom corners: `QTokens.Radius.notchClosed` (12) closed, `QTokens.Radius.xl` (16) open.
    var bottomRadius: CGFloat
    /// The concave fillets at the top, outside the body: `QTokens.Radius.ear` (10).
    var earRadius: CGFloat = QTokens.Radius.ear

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { .init(bottomRadius, earRadius) }
        set {
            bottomRadius = newValue.first
            earRadius = newValue.second
        }
    }

    /// The body (everything but the ears) inside `rect`.
    func bodyRect(in rect: CGRect) -> CGRect {
        rect.insetBy(dx: min(earRadius, rect.width / 2), dy: 0)
    }

    func path(in rect: CGRect) -> Path {
        let body = bodyRect(in: rect)
        guard body.width > 0, rect.height > 0 else { return Path() }
        let ear = max(0, min(earRadius, rect.height, (rect.width - body.width) / 2))
        let bottom = max(0, min(bottomRadius, rect.height - ear, body.width / 2))

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        // Left ear: from the menu bar, curving down into the body's left edge.
        path.addArc(tangent1End: CGPoint(x: body.minX, y: rect.minY), tangent2End: CGPoint(x: body.minX, y: rect.maxY), radius: ear)
        // Bottom-left and bottom-right corners.
        path.addArc(tangent1End: CGPoint(x: body.minX, y: rect.maxY), tangent2End: CGPoint(x: body.maxX, y: rect.maxY), radius: bottom)
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: rect.maxY), tangent2End: CGPoint(x: body.maxX, y: rect.minY), radius: bottom)
        // Right ear: back up and out along the menu bar.
        path.addArc(tangent1End: CGPoint(x: body.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY), radius: ear)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
