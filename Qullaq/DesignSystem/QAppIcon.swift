//
//  QAppIcon.swift
//  Qullaq
//
//  The app icon drawing: #9418ED logo pixels on a #0A0A0F squircle. scripts/make-icon.swift
//  draws the same thing from the same grid (it reads QLogoGrid.rows from QPixelLogo.swift).
//

import AppKit

/// macOS icon grid (824/1024 body,
/// 185.4/1024 corner radius) with the logo centered on whole-pixel cells.
enum AppIconDrawing {
    static let bodyFraction: CGFloat = 824.0 / 1024.0
    static let cornerFraction: CGFloat = 185.4 / 1024.0

    static func draw(in rect: CGRect) {
        let side = rect.width
        let body = (side * bodyFraction).rounded()
        let origin = ((side - body) / 2).rounded()
        let squircle = NSBezierPath(
            roundedRect: NSRect(x: origin, y: origin, width: body, height: body),
            xRadius: side * cornerFraction,
            yRadius: side * cornerFraction
        )
        QTokens.Palette.surfaceNS.setFill()
        squircle.fill()

        NSGraphicsContext.current?.shouldAntialias = false
        let cell = (body / CGFloat(QLogoGrid.gridSize)).rounded(.down)
        let logoSide = cell * CGFloat(QLogoGrid.gridSize)
        let logoOrigin = (origin + (body - logoSide) / 2).rounded()
        QTokens.Palette.primaryNS.setFill()
        for position in QLogoGrid.cells {
            NSRect(x: logoOrigin + CGFloat(position.x) * cell, y: logoOrigin + CGFloat(position.y) * cell, width: cell, height: cell).fill()
        }
        NSGraphicsContext.current?.shouldAntialias = true
    }
}
