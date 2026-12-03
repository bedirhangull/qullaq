#!/usr/bin/env swift
//
//  make-icon.swift
//  Draws Qullaq's 1024px app icon: electric purple squircle, white ear, neon sound arcs.
//
//  Usage: swift scripts/make-icon.swift <output.png>
//

import AppKit
import CoreGraphics

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let size: CGFloat = 1024

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let purple = color(0xA21CFF)
let purpleHot = color(0xCB4DFF)
let purpleDeep = color(0x6400F0)
let lilac = color(0xE6CCFF)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("bitmap") }
rep.size = NSSize(width: size, height: size)

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

// macOS icon grid: 824pt squircle centered on a 1024 canvas.
let inset: CGFloat = 100
let tile = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let radius: CGFloat = 185
let tilePath = CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil)

// Soft drop shadow under the tile.
cg.saveGState()
cg.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x2A0050, 0.55).cgColor)
cg.addPath(tilePath)
cg.setFillColor(purpleDeep.cgColor)
cg.fillPath()
cg.restoreGState()

// Background gradient: neon top-left -> electric -> deep violet bottom-right.
cg.saveGState()
cg.addPath(tilePath)
cg.clip()
let bg = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [purpleHot.cgColor, purple.cgColor, purpleDeep.cgColor] as CFArray,
    locations: [0, 0.48, 1]
)!
cg.drawLinearGradient(bg, start: CGPoint(x: tile.minX, y: tile.maxY), end: CGPoint(x: tile.maxX, y: tile.minY), options: [])

// Glow blob behind the glyph.
let glow = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [color(0xF2C8FF, 0.55).cgColor, color(0xCB4DFF, 0.0).cgColor] as CFArray,
    locations: [0, 1]
)!
cg.drawRadialGradient(glow, startCenter: CGPoint(x: 430, y: 560), startRadius: 0, endCenter: CGPoint(x: 430, y: 560), endRadius: 360, options: [])

// Top sheen.
let sheen = CGGradient(
    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
    colors: [NSColor.white.withAlphaComponent(0.22).cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray,
    locations: [0, 1]
)!
cg.drawLinearGradient(sheen, start: CGPoint(x: 0, y: tile.maxY), end: CGPoint(x: 0, y: tile.midY + 40), options: [])
cg.restoreGState()

// Ear glyph (SF Symbol), tinted white.
let config = NSImage.SymbolConfiguration(pointSize: 430, weight: .semibold)
if let symbol = NSImage(systemSymbolName: "ear", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
    let glyphSize = symbol.size
    let tinted = NSImage(size: glyphSize)
    tinted.lockFocus()
    symbol.draw(in: NSRect(origin: .zero, size: glyphSize))
    NSColor.white.set()
    NSRect(origin: .zero, size: glyphSize).fill(using: .sourceAtop)
    tinted.unlockFocus()

    let glyphRect = NSRect(
        x: 388 - glyphSize.width / 2,
        y: size / 2 - glyphSize.height / 2 - 6,
        width: glyphSize.width,
        height: glyphSize.height
    )
    cg.saveGState()
    cg.setShadow(offset: CGSize(width: 0, height: -8), blur: 22, color: color(0x3A0080, 0.45).cgColor)
    tinted.draw(in: glyphRect)
    cg.restoreGState()
}

// Three sound arcs to the right of the ear.
let center = CGPoint(x: 540, y: size / 2)
let arcs: [(radius: CGFloat, width: CGFloat, alpha: CGFloat)] = [(120, 34, 1.0), (190, 30, 0.85), (260, 26, 0.65)]
cg.setLineCap(.round)
for arc in arcs {
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 18, color: purpleHot.withAlphaComponent(0.9).cgColor)
    cg.setStrokeColor(lilac.withAlphaComponent(arc.alpha).cgColor)
    cg.setLineWidth(arc.width)
    let span: CGFloat = .pi / 4.2
    cg.addArc(center: center, radius: arc.radius, startAngle: -span, endAngle: span, clockwise: false)
    cg.strokePath()
    cg.restoreGState()
}

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
try png.write(to: URL(fileURLWithPath: outputPath))
print("wrote \(outputPath)")
