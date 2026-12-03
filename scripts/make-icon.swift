#!/usr/bin/env swift
//
//  make-icon.swift
//  Draws Qullaq's 1024px app icon as 16-bit pixel art: a 32×32 pixel grid (32 px per pixel)
//  holding a stair-stepped squircle filled with a dithered linear purple gradient, a white
//  pixel ear with an ink outline, and three pixel sound arcs.
//
//  Usage: swift scripts/make-icon.swift <output.png>
//
//  The ear sprite matches `PixelArt.earLarge` in Qullaq/UI/Components/PixelArt.swift:
//  change both together.
//

import AppKit
import CoreGraphics

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon_1024.png"
let canvas = 1024
let grid = 32
let cell = canvas / grid

struct RGBA { var r, g, b, a: Double }

func hex(_ value: UInt32, _ alpha: Double = 1) -> RGBA {
    RGBA(
        r: Double((value >> 16) & 0xFF) / 255,
        g: Double((value >> 8) & 0xFF) / 255,
        b: Double(value & 0xFF) / 255,
        a: alpha
    )
}

// Palette: the linear gradient is quantized into these steps (light top-left → deep bottom-right).
let ramp: [RGBA] = [hex(0xE58BFF), hex(0xCB4DFF), hex(0xA21CFF), hex(0x7F0AF7), hex(0x5A00D6), hex(0x3F00A8)]
let ink = hex(0x1E0040)
let white = hex(0xFFFFFF)
let lilac = hex(0xE6CCFF)
let lilacDeep = hex(0xC69CFF)
let bevelLight = hex(0xF6D9FF)

// MARK: - Pixel buffer (row 0 = top)

var pixels = [[RGBA?]](repeating: [RGBA?](repeating: nil, count: grid), count: grid)

func blend(_ top: RGBA, over bottom: RGBA?) -> RGBA {
    guard let bottom else { return top }
    let a = top.a + bottom.a * (1 - top.a)
    guard a > 0 else { return top }
    return RGBA(
        r: (top.r * top.a + bottom.r * bottom.a * (1 - top.a)) / a,
        g: (top.g * top.a + bottom.g * bottom.a * (1 - top.a)) / a,
        b: (top.b * top.a + bottom.b * bottom.a * (1 - top.a)) / a,
        a: a
    )
}

func plot(_ x: Int, _ y: Int, _ color: RGBA) {
    guard (0..<grid).contains(x), (0..<grid).contains(y) else { return }
    pixels[y][x] = blend(color, over: pixels[y][x])
}

// MARK: - Tile: stair-stepped squircle, cells 3...28

let tileMin = 3, tileMax = 28
let cornerRadius = 6.0

func insideTile(_ x: Int, _ y: Int) -> Bool {
    guard (tileMin...tileMax).contains(x), (tileMin...tileMax).contains(y) else { return false }
    let cx = Double(x) + 0.5, cy = Double(y) + 0.5
    let lo = Double(tileMin) + cornerRadius, hi = Double(tileMax + 1) - cornerRadius
    let dx = cx < lo ? lo - cx : (cx > hi ? cx - hi : 0)
    let dy = cy < lo ? lo - cy : (cy > hi ? cy - hi : 0)
    return dx * dx + dy * dy <= cornerRadius * cornerRadius
}

// 4×4 Bayer matrix for ordered dithering between gradient steps.
let bayer: [[Double]] = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]].map { $0.map { ($0 + 0.5) / 16 } }

let span = Double(tileMax - tileMin)
for y in 0..<grid {
    for x in 0..<grid where insideTile(x, y) {
        // Linear gradient along the top-left → bottom-right diagonal.
        let t = ((Double(x - tileMin) + Double(y - tileMin)) / (2 * span)).clamped
        let position = t * Double(ramp.count - 1)
        var index = Int(position)
        if position - Double(index) > bayer[y % 4][x % 4] { index += 1 }
        plot(x, y, ramp[min(index, ramp.count - 1)])
    }
}

// Bevel: light edge on the top/left rim, dark edge on the bottom/right rim, ink outline outside.
for y in 0..<grid {
    for x in 0..<grid where insideTile(x, y) {
        let topOrLeftEdge = !insideTile(x, y - 1) || !insideTile(x - 1, y)
        let bottomOrRightEdge = !insideTile(x, y + 1) || !insideTile(x + 1, y)
        if topOrLeftEdge && !bottomOrRightEdge { plot(x, y, bevelLight.with(alpha: 0.55)) }
        if bottomOrRightEdge && !topOrLeftEdge { plot(x, y, hex(0x2A0070, 0.55)) }
    }
}

// MARK: - Sprites

/// Draws a sprite: '#' is body, '+' is an ink line inside the body, '.' is empty. Enclosed holes
/// become ink too, the outside gets a 1-pixel ink outline, and body pixels facing the lower right
/// are shaded lilac.
func drawSprite(_ rows: [String], at origin: (x: Int, y: Int), shadow: RGBA?) {
    let chars = rows.map { Array($0) }
    let mask = chars.map { $0.map { $0 != "." } }
    let height = mask.count, width = mask[0].count
    func filled(_ x: Int, _ y: Int) -> Bool {
        (0..<height).contains(y) && (0..<width).contains(x) && mask[y][x]
    }
    // Flood-fill the padded box from its corner to tell the outside from enclosed holes.
    var outside = Set<[Int]>()
    var queue = [[-1, -1]]
    while let p = queue.popLast() {
        let (x, y) = (p[0], p[1])
        guard (-1...width).contains(x), (-1...height).contains(y), !filled(x, y), !outside.contains(p) else { continue }
        outside.insert(p)
        queue += [[x + 1, y], [x - 1, y], [x, y + 1], [x, y - 1]]
    }
    func isOutside(_ x: Int, _ y: Int) -> Bool { outside.contains([x, y]) || !(-1...width).contains(x) || !(-1...height).contains(y) }
    func outline(_ x: Int, _ y: Int) -> Bool {
        isOutside(x, y) && (filled(x - 1, y) || filled(x + 1, y) || filled(x, y - 1) || filled(x, y + 1))
    }
    func solid(_ x: Int, _ y: Int) -> Bool { !isOutside(x, y) || outline(x, y) }
    if let shadow {
        for y in -1...height { for x in -1...width where solid(x, y) && !solid(x + 1, y + 1) {
            plot(origin.x + x + 1, origin.y + y + 1, shadow)
        } }
    }
    for y in -1...height {
        for x in -1...width {
            let inkLine = filled(x, y) && chars[y][x] == "+"
            if inkLine || outline(x, y) || (!filled(x, y) && !isOutside(x, y)) {
                plot(origin.x + x, origin.y + y, ink)
            } else if filled(x, y) {
                let right = isOutside(x + 1, y), below = isOutside(x, y + 1)
                plot(origin.x + x, origin.y + y, right && below ? lilacDeep : (right || below ? lilac : white))
            }
        }
    }
}

// Keep in sync with PixelArt.earLarge.
let ear = [
    "....######..",
    "..##########",
    ".###########",
    "####++++####",
    "###+####+###",
    "##+######+##",
    "##+###++#+##",
    "##+##+##+##.",
    "##+##+####..",
    "##+###+###..",
    "###+######..",
    "####+####...",
    "#####+##....",
    "########....",
    ".######.....",
    "..####......",
]

drawSprite(ear, at: (x: 5, y: 8), shadow: hex(0x22005A, 0.5))

// MARK: - Sound arcs (hand-placed pixel brackets to the right of the ear)

let arcs: [(rows: [String], origin: (x: Int, y: Int), color: RGBA)] = [
    (["#.", ".#", ".#", ".#", ".#", "#."], (19, 13), white),
    (["#..", ".#.", "..#", "..#", "..#", "..#", "..#", "..#", ".#.", "#.."], (22, 11), hex(0xF3E6FF)),
    (["#..", ".#.", ".#.", "..#", "..#", "..#", "..#", "..#", "..#", "..#", "..#", ".#.", ".#.", "#.."], (25, 9), lilac),
]
for arc in arcs {
    var cells: [(Int, Int)] = []
    for (dy, row) in arc.rows.enumerated() {
        for (dx, char) in row.enumerated() where char == "#" { cells.append((arc.origin.x + dx, arc.origin.y + dy)) }
    }
    for (x, y) in cells where !cells.contains(where: { $0 == (x + 1, y + 1) }) { plot(x + 1, y + 1, hex(0x22005A, 0.5)) }
    for (x, y) in cells { plot(x, y, arc.color) }
}

// MARK: - Render

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: canvas, pixelsHigh: canvas,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
) else { fatalError("bitmap") }

NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = context
let cg = context.cgContext
cg.setShouldAntialias(false)
cg.clear(CGRect(x: 0, y: 0, width: canvas, height: canvas))
for y in 0..<grid {
    for x in 0..<grid {
        guard let p = pixels[y][x] else { continue }
        cg.setFillColor(CGColor(srgbRed: p.r, green: p.g, blue: p.b, alpha: p.a))
        cg.fill(CGRect(x: x * cell, y: canvas - (y + 1) * cell, width: cell, height: cell))
    }
}
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
try png.write(to: URL(fileURLWithPath: outputPath))
print("wrote \(outputPath)")

extension Double {
    var clamped: Double { Swift.min(1, Swift.max(0, self)) }
}

extension RGBA {
    func with(alpha: Double) -> RGBA { RGBA(r: r, g: g, b: b, a: alpha) }
}
