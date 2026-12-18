//
//  QullaqTheme.swift
//  Qullaq
//
//  Design tokens. The panel is pure black like the hardware notch; hierarchy comes from type
//  and white opacity, not color. Violet is the one accent and stays small: the logo, the active
//  navigation item, links. Red means recording, nothing else.
//

import AppKit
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
    // MARK: Surfaces

    /// Rows, cards, fields. One level above the black panel.
    static let surface = Color.white.opacity(0.06)
    static let surfaceHover = Color.white.opacity(0.09)
    static let surfacePressed = Color.white.opacity(0.13)
    static let hairline = Color.white.opacity(0.08)

    // MARK: Text

    static let text = Color.white.opacity(0.92)
    static let textSecondary = Color.white.opacity(0.58)
    static let textTertiary = Color.white.opacity(0.36)

    // MARK: Color

    /// The single accent. Use sparingly: logo, active nav, links, a selected state.
    static let accent = Color(hex: 0xB49CFF)
    static let accentSoft = Color(hex: 0xB49CFF, alpha: 0.14)
    /// Recording only.
    static let recording = Color(hex: 0xFF453A)
    static let success = Color(hex: 0x30D158)
    static let warning = Color(hex: 0xFFD60A)
    static let danger = Color(hex: 0xFF6961)

    /// The menu bar ear on displays without a notch (a full-color image, not a template).
    static let statusIcon = NSColor(srgbRed: 0x94 / 255, green: 0x18 / 255, blue: 0xED / 255, alpha: 1)

    /// The pixel logo's linear gradient (matches the app icon's ramp, a step lighter for dark UI).
    static let logoGradient = LinearGradient(
        colors: [Color(hex: 0xE2B8FF), Color(hex: 0xB07CFF), Color(hex: 0x8A5CFF)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // MARK: Type (SF Pro; weight + size + opacity build the hierarchy)

    enum Font {
        static let title = SwiftUI.Font.system(size: 15, weight: .semibold)
        static let headline = SwiftUI.Font.system(size: 13, weight: .semibold)
        static let body = SwiftUI.Font.system(size: 12.5)
        static let callout = SwiftUI.Font.system(size: 12, weight: .medium)
        static let caption = SwiftUI.Font.system(size: 11)
        static let captionStrong = SwiftUI.Font.system(size: 11, weight: .medium)
        static let micro = SwiftUI.Font.system(size: 10, weight: .medium)
        static let numbers = SwiftUI.Font.system(size: 11, weight: .medium).monospacedDigit()
    }

    // MARK: Spacing / shape

    static let radius: CGFloat = 12
    static let radiusSmall: CGFloat = 8

    // MARK: Motion

    /// The panel growing out of the notch: a short, nearly critically damped spring.
    static let open = Animation.spring(response: 0.36, dampingFraction: 0.86)
    /// Closing back into the hardware: no overshoot.
    static let close = Animation.spring(response: 0.3, dampingFraction: 1.0)
    /// Content entering (screen swaps, rows appearing): strong ease-out.
    static let enter = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.24)
    /// Content leaving: quicker than it came in.
    static let exit = Animation.easeOut(duration: 0.12)
    /// Press feedback.
    static let press = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.12)
    /// Hover color changes.
    static let hover = Animation.easeOut(duration: 0.15)

    static func speakerColor(_ source: TranscriptSource) -> Color {
        source == .me ? text : accent
    }
}
