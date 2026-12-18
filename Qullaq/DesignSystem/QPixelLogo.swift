//
//  QPixelLogo.swift
//  Qullaq
//
//  The Qullaq mark: a 7×7 pixel shape centered in a 9×9 grid (one empty cell around it),
//  always #9418ED, always still. Drawn from code so every size is crisp: cells are whole
//  points (18 pt = 2 pt cells) and nothing is anti-aliased.
//

import AppKit
import SwiftUI

enum QLogoGrid {
    /// The shape, row by row. "X" = filled. The single source for every logo, icon and image.
    static let rows = [
        "XXXXX..",
        "X....X.",
        "X.XX..X",
        "X.XX..X",
        "X.XX..X",
        "X....X.",
        "XXXXX..",
    ]
    /// Cells on each side of the drawing area.
    static let gridSize = 9
    /// Empty cells around the shape.
    static let margin = 1

    /// Filled cells in 9×9 grid coordinates (x right, y down).
    static let cells: [(x: Int, y: Int)] = rows.enumerated().flatMap { y, row in
        row.enumerated().compactMap { x, character in
            character == "X" ? (x + margin, y + margin) : nil
        }
    }

    /// Whole-point cell size for a requested logo size (rounded down, at least 1).
    static func cellSize(for size: CGFloat) -> CGFloat {
        max(1, (size / CGFloat(gridSize)).rounded(.down))
    }

    /// An NSImage of the logo (menu bar item, app icon). Pixels are filled without anti-aliasing.
    static func image(size: CGFloat, color: NSColor = QTokens.Palette.primaryNS, background: NSColor? = nil) -> NSImage {
        let cell = cellSize(for: size)
        let side = cell * CGFloat(gridSize)
        let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
            NSGraphicsContext.current?.shouldAntialias = false
            NSGraphicsContext.current?.imageInterpolation = .none
            if let background {
                background.setFill()
                NSRect(x: 0, y: 0, width: side, height: side).fill()
            }
            color.setFill()
            for cellPosition in cells {
                NSRect(x: CGFloat(cellPosition.x) * cell, y: CGFloat(cellPosition.y) * cell, width: cell, height: cell).fill()
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "Qullaq"
        return image
    }
}

/// The logo as a SwiftUI view. `size` is snapped down to a multiple of 9 points.
struct QPixelLogo: View {
    var size: CGFloat = QTokens.Size.logoNotch

    private var cell: CGFloat { QLogoGrid.cellSize(for: size) }
    private var side: CGFloat { cell * CGFloat(QLogoGrid.gridSize) }

    var body: some View {
        Canvas(rendersAsynchronously: false) { context, _ in
            var path = Path()
            for position in QLogoGrid.cells {
                path.addRect(CGRect(x: CGFloat(position.x) * cell, y: CGFloat(position.y) * cell, width: cell, height: cell))
            }
            context.fill(path, with: .color(QTokens.Palette.primary))
        }
        .frame(width: side, height: side)
        .accessibilityElement()
        .accessibilityLabel("Qullaq")
    }
}
