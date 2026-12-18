#!/usr/bin/env swift
//
//  make-icon.swift
//  Draws Qullaq's app icon: the pixel logo in #9418ED on a #0A0A0F squircle
//  (macOS icon grid: 824 px body, 185.4 px corner radius). Cells are whole pixels and drawn
//  without anti-aliasing.
//
//  The grid and colors are read from the app's sources, so the icon, the notch logo and the
//  menu bar item can never drift apart:
//    - QLogoGrid.rows in Qullaq/DesignSystem/QPixelLogo.swift
//    - Palette.primary / Palette.surface in Qullaq/DesignSystem/QTokens.swift
//
//  Usage: swift scripts/make-icon.swift <output.png> [pixels]   (default 1024)
//  Each size is drawn natively (not downscaled), so small icons keep sharp whole-pixel cells.
//

import AppKit
import Foundation

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

func source(_ relative: String) -> String {
    let url = root.appendingPathComponent(relative)
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
        FileHandle.standardError.write(Data("Cannot read \(url.path)\n".utf8))
        exit(1)
    }
    return text
}

func firstMatch(_ pattern: String, in text: String) -> String? {
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
          let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
          let range = Range(match.range(at: 1), in: text) else { return nil }
    return String(text[range])
}

// Logo rows: the string literals inside `static let rows = [ … ]`.
let logoSource = source("Qullaq/DesignSystem/QPixelLogo.swift")
guard let rowsBlock = firstMatch(#"static let rows = \[(.*?)\]"#, in: logoSource) else {
    FileHandle.standardError.write(Data("QLogoGrid.rows not found\n".utf8)); exit(1)
}
let rows = rowsBlock.components(separatedBy: "\"").enumerated().compactMap { $0.offset % 2 == 1 ? $0.element : nil }
let gridSize = Int(firstMatch(#"static let gridSize = (\d+)"#, in: logoSource) ?? "9") ?? 9
let margin = Int(firstMatch(#"static let margin = (\d+)"#, in: logoSource) ?? "1") ?? 1

// Colors from the palette.
let tokens = source("Qullaq/DesignSystem/QTokens.swift")
func paletteHex(_ name: String) -> UInt32 {
    guard let hex = firstMatch("static let \(name) = Color\\(qHex: 0x([0-9A-Fa-f]{6})\\)", in: tokens),
          let value = UInt32(hex, radix: 16) else {
        FileHandle.standardError.write(Data("Palette.\(name) not found\n".utf8)); exit(1)
    }
    return value
}
func color(_ value: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1)
}
let primary = color(paletteHex("primary"))
let surface = color(paletteHex("surface"))

// Draw.
let canvas = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 1024 : 1024
let scale = CGFloat(canvas) / 1024
let bodySide = (824 * scale).rounded()
let cornerRadius = 185.4 * scale
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: canvas, pixelsHigh: canvas, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { exit(1) }
bitmap.size = NSSize(width: canvas, height: canvas)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = context
let flip = NSAffineTransform()
flip.translateX(by: 0, yBy: CGFloat(canvas))
flip.scaleX(by: 1, yBy: -1)
flip.concat()

let origin = ((CGFloat(canvas) - bodySide) / 2).rounded(.down)
surface.setFill()
NSBezierPath(roundedRect: NSRect(x: origin, y: origin, width: bodySide, height: bodySide),
             xRadius: cornerRadius, yRadius: cornerRadius).fill()

context.shouldAntialias = false
let cell = max(1, (bodySide / CGFloat(gridSize)).rounded(.down))
let logoOrigin = (origin + (bodySide - cell * CGFloat(gridSize)) / 2).rounded()
primary.setFill()
for (y, row) in rows.enumerated() {
    for (x, character) in row.enumerated() where character == "X" {
        NSRect(x: logoOrigin + CGFloat(x + margin) * cell, y: logoOrigin + CGFloat(y + margin) * cell,
               width: cell, height: cell).fill()
    }
}
NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
do {
    try png.write(to: URL(fileURLWithPath: outputPath))
    print("Wrote \(outputPath) (\(rows.count) logo rows, \(cell) px cells)")
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8)); exit(1)
}
