//
//  QullaqTheme.swift
//  Qullaq
//
//  "Cırtlak mor" — the loud electric purple everything is built around.
//

import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

enum Q {
    // MARK: Purple
    /// Signature electric purple.
    static let purple = Color(hex: 0xA21CFF)
    /// Hotter, lighter neon used for highlights and the "me" speaker.
    static let purpleHot = Color(hex: 0xCB4DFF)
    /// Deep violet for gradients' far end.
    static let purpleDeep = Color(hex: 0x6400F0)
    /// Almost-black purple used as panel tint.
    static let purpleInk = Color(hex: 0x12001E)
    /// Soft lilac for the "them" speaker and secondary chips.
    static let lilac = Color(hex: 0xE6CCFF)

    static let gradient = LinearGradient(colors: [purpleHot, purple, purpleDeep], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let panelBackground = LinearGradient(colors: [.black, .black, purpleInk], startPoint: .top, endPoint: .bottom)

    // MARK: Text
    static let text = Color.white
    static let textDim = Color.white.opacity(0.62)
    static let textFaint = Color.white.opacity(0.38)
    static let hairline = Color.white.opacity(0.08)
    static let card = Color.white.opacity(0.05)
    static let cardHover = Color.white.opacity(0.08)

    // MARK: Status
    static let danger = Color(hex: 0xFF4D6D)
    static let success = Color(hex: 0x7CFFB2)
    static let warning = Color(hex: 0xFFC857)

    // MARK: Motion
    static let openSpring = Animation.spring(response: 0.42, dampingFraction: 0.82)
    static let closeSpring = Animation.spring(response: 0.45, dampingFraction: 1.0)
    static let quick = Animation.easeOut(duration: 0.18)

    static func speakerColor(_ source: TranscriptSource) -> Color {
        source == .me ? purpleHot : lilac
    }
}
