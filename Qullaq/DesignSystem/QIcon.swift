//
//  QIcon.swift
//  Qullaq
//
//  The icon set: SF Symbols, Regular weight, 13–15 pt. The names mirror design/qullaq-parts.js.
//

import SwiftUI

enum QIcon: String, CaseIterable {
    case clock = "clock"
    case sliders = "slider.horizontal.3"
    case chevronUp = "chevron.up"
    case chevronLeft = "chevron.left"
    case chevronRight = "chevron.right"
    case chevronDown = "chevron.down"
    case mic = "mic"
    case waveform = "waveform"
    case stop = "stop.fill"
    case pause = "pause"
    case play = "play.fill"
    case check = "checkmark"
    case close = "xmark"
    case retry = "arrow.clockwise"
    case search = "magnifyingglass"
    case calendar = "calendar"
    case plus = "plus"
    case arrowUpRight = "arrow.up.right"
    case lock = "lock"

    func image(size: CGFloat = QTokens.Size.icon, weight: Font.Weight = .regular) -> some View {
        Image(systemName: rawValue)
            .font(.system(size: size, weight: weight))
            .accessibilityHidden(true)
    }
}
