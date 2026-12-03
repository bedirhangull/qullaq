//
//  PixelArt.swift
//  Qullaq
//
//  16-bit style sprites (the ear and the "qullaq" wordmark) drawn as SwiftUI shapes, so they
//  can be filled with `Q.logoGradient` like any other shape. In the rows, '#' is a filled pixel and
//  anything else is empty.
//

import SwiftUI

enum PixelArt {
    /// The app icon's ear (scripts/make-icon.swift draws the same rows; '+' marks its ink lines).
    static let earLarge: [String] = [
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

    /// A coarser ear for the closed notch and other glyphs under 20 pt.
    static let earSmall: [String] = [
        "..####..",
        ".######.",
        "###..###",
        "##.##.##",
        "##.#.###",
        "##.#.##.",
        "###.##..",
        "######..",
        ".####...",
        "..##....",
    ]

    /// 9-row glyphs: rows 0–1 ascender, 2–6 x-height, 7–8 descender.
    static let glyphs: [Character: [String]] = [
        "q": ["....", "....", ".###", "#..#", "#..#", "#..#", ".###", "...#", "...#"],
        "u": ["....", "....", "#..#", "#..#", "#..#", "#..#", ".###", "....", "...."],
        "l": ["##.", ".#.", ".#.", ".#.", ".#.", ".#.", ".##", "...", "..."],
        "a": ["....", "....", ".##.", "...#", ".###", "#..#", ".###", "....", "...."],
    ]

    /// Lays glyphs out side by side with one empty column between them.
    static func word(_ text: String) -> [String] {
        let letters = text.lowercased().compactMap { glyphs[$0] }
        return (0..<9).map { row in letters.map { $0[row] }.joined(separator: ".") }
    }

    static func width(_ rows: [String]) -> Int { rows.map(\.count).max() ?? 0 }

    /// Pixel edge in points, snapped to half points so pixels land on the Retina grid.
    static func pixelSize(fitting height: CGFloat, rows: Int) -> CGFloat {
        max(0.5, (height / CGFloat(max(rows, 1)) * 2).rounded() / 2)
    }
}

/// A pixel mask as a shape: one rectangle per horizontal run of '#'.
struct PixelShape: Shape {
    let rows: [String]

    func path(in rect: CGRect) -> Path {
        let columns = PixelArt.width(rows)
        guard !rows.isEmpty, columns > 0 else { return Path() }
        let pixel = min(rect.width / CGFloat(columns), rect.height / CGFloat(rows.count))
        var path = Path()
        for (y, row) in rows.enumerated() {
            var runStart: Int?
            for (x, character) in Array(row + ".").enumerated() {
                if character == "#" {
                    if runStart == nil { runStart = x }
                } else if let start = runStart {
                    path.addRect(CGRect(
                        x: rect.minX + CGFloat(start) * pixel,
                        y: rect.minY + CGFloat(y) * pixel,
                        width: CGFloat(x - start) * pixel,
                        height: pixel
                    ))
                    runStart = nil
                }
            }
        }
        return path
    }
}
