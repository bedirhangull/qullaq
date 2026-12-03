#!/usr/bin/env swift
//
//  make-background.swift
//  Draws the DMG window background: a calm light-grey field, a chunky pixel arrow between the
//  app icon and the Applications link, and a one-line hint. Writes background.png (1x) and
//  background@2x.png; dmgbuild combines them into a HiDPI TIFF.
//
//  Usage: swift scripts/dmg/make-background.swift <output-dir>
//
//  Layout must match scripts/dmg/settings.py (640×400 window, icons centred at y = 180,
//  x = 170 and 470).
//

import AppKit

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let width = 640.0, height = 400.0

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

// Pixel arrow, 1 = filled. Drawn with 6 pt cells, centred between the icons.
let arrow = [
    "..........11.....",
    "..........111....",
    "..........1111...",
    "11111111111111...",
    "111111111111111..",
    "11111111111111...",
    "..........1111...",
    "..........111....",
    "..........11.....",
]

func render(scale: CGFloat) throws {
    let pixelsWide = Int(width * scale), pixelsHigh = Int(height * scale)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixelsWide, pixelsHigh: pixelsHigh,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ) else { fatalError("bitmap") }
    rep.size = NSSize(width: width, height: height)

    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    let cg = context.cgContext

    // Background.
    color(0xF5F5F7).setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()

    // Arrow (flipped: rows go down from the top).
    cg.setShouldAntialias(false)
    let cell = 6.0
    let arrowWidth = Double(arrow[0].count) * cell, arrowHeight = Double(arrow.count) * cell
    let originX = (width - arrowWidth) / 2, topY = 180 - arrowHeight / 2
    color(0xC7C7CC).setFill()
    for (row, line) in arrow.enumerated() {
        for (column, character) in line.enumerated() where character == "1" {
            let x = originX + Double(column) * cell
            let yFromTop = topY + Double(row) * cell
            NSRect(x: x, y: height - yFromTop - cell, width: cell, height: cell).fill()
        }
    }
    cg.setShouldAntialias(true)

    // Hint.
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let hint = NSAttributedString(
        string: "Kurmak için Qullaq'ı Applications klasörüne sürükleyin",
        attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .regular),
            .foregroundColor: color(0x6E6E73),
            .paragraphStyle: paragraph,
        ]
    )
    hint.draw(in: NSRect(x: 0, y: height - 318 - 18, width: width, height: 18))

    NSGraphicsContext.restoreGraphicsState()

    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
    let name = scale == 1 ? "background.png" : "background@\(Int(scale))x.png"
    try png.write(to: outputDirectory.appendingPathComponent(name))
}

try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
try render(scale: 1)
try render(scale: 2)
print("wrote background.png + background@2x.png to \(outputDirectory.path)")
