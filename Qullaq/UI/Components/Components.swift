//
//  Components.swift
//  Qullaq
//
//  Shared building blocks. Quiet by default: black panel, white type at a few opacities,
//  soft white surfaces, and the violet accent only where something is selected or branded.
//

import SwiftUI

// MARK: - Logo

/// Pixel ear in the logo gradient + pixel "qullaq" in plain white.
struct QullaqWordmark: View {
    var size: CGFloat = 13

    private static let rows = PixelArt.word("qullaq")

    var body: some View {
        let pixel = PixelArt.pixelSize(fitting: size, rows: 7)
        HStack(spacing: pixel * 3) {
            EarGlyph(size: size)
            PixelShape(rows: Self.rows)
                .fill(Q.text)
                .frame(
                    width: CGFloat(PixelArt.width(Self.rows)) * pixel,
                    height: CGFloat(Self.rows.count) * pixel
                )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Qullaq")
    }
}

/// The pixel ear. `animating` makes it breathe gently (opacity only; off with Reduce Motion).
struct EarGlyph: View {
    var size: CGFloat = 14
    var animating = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        let rows = size >= 20 ? PixelArt.earLarge : PixelArt.earSmall
        let pixel = PixelArt.pixelSize(fitting: size, rows: rows.count)
        PixelShape(rows: rows)
            .fill(Q.logoGradient)
            .frame(width: CGFloat(PixelArt.width(rows)) * pixel, height: CGFloat(rows.count) * pixel)
            .opacity(dimmed ? 0.5 : 1)
            .onAppear { setBreathing(animating) }
            .onChange(of: animating) { _, isAnimating in setBreathing(isAnimating) }
            .accessibilityHidden(true)
    }

    private func setBreathing(_ on: Bool) {
        if on && !reduceMotion {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { dimmed = true }
        } else {
            withAnimation(Q.hover) { dimmed = false }
        }
    }
}

// MARK: - Buttons

/// The one main action on a screen: white capsule, black label (like system HUD buttons).
struct PrimaryButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, compact: compact, kind: .primary)
    }
}

/// Everything else: a soft white surface. Pass `tint` for a colored label (e.g. `Q.danger`).
struct SecondaryButtonStyle: ButtonStyle {
    var compact = false
    var tint: Color = Q.text

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration, compact: compact, kind: .secondary(tint))
    }
}

/// Text-only button for low-emphasis actions ("Kapat", "Tümü").
struct PlainTextButtonStyle: ButtonStyle {
    var tint: Color = Q.textSecondary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Q.Font.callout)
            .foregroundStyle(tint.opacity(configuration.isPressed ? 0.6 : 1))
            .contentShape(Rectangle())
    }
}

private struct StyledButton: View {
    enum Kind {
        case primary
        case secondary(Color)
    }

    let configuration: ButtonStyleConfiguration
    let compact: Bool
    let kind: Kind

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(compact ? Q.Font.captionStrong : Q.Font.callout)
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? 10 : 14)
            .padding(.vertical, compact ? 5 : 8)
            .background(Capsule().fill(background))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(Q.press, value: configuration.isPressed)
            .animation(Q.hover, value: hovering)
            .onHover { hovering = $0 && isEnabled }
    }

    private var foreground: Color {
        switch kind {
        case .primary: return .black
        case .secondary(let tint): return tint
        }
    }

    private var background: Color {
        switch kind {
        case .primary:
            return .white.opacity(configuration.isPressed ? 0.78 : (hovering ? 0.86 : 0.94))
        case .secondary:
            return configuration.isPressed ? Q.surfacePressed : (hovering ? Q.surfaceHover : Q.surface)
        }
    }
}

struct IconButton: View {
    let systemName: String
    var active = false
    var help: String
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(active ? Q.text : (hovering ? Q.textSecondary : Q.textTertiary))
                .frame(width: 26, height: 26)
                .background(Circle().fill(active ? Q.surfaceHover : (hovering ? Q.surface : .clear)))
                .contentShape(Circle())
        }
        .buttonStyle(PressScaleStyle())
        .animation(Q.hover, value: hovering)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

/// Plain button that only adds press feedback; for rows and tiles that draw their own look.
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        PressScaleBody(configuration: configuration, scale: scale)
    }
}

private struct PressScaleBody: View {
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(Q.press, value: configuration.isPressed)
    }
}

// MARK: - Chips & labels

/// Small neutral capsule. A `dot` color carries status (red = recording, yellow = warning…).
struct Chip: View {
    let text: String
    var dot: Color?

    var body: some View {
        HStack(spacing: 5) {
            if let dot {
                Circle().fill(dot).frame(width: 6, height: 6)
            }
            Text(text)
                .font(Q.Font.micro)
                .foregroundStyle(Q.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(Q.surface))
    }
}

/// Sentence-case section heading with an optional trailing note.
struct SectionTitle: View {
    let text: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(Q.Font.captionStrong)
                .foregroundStyle(Q.textSecondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textTertiary)
            }
        }
    }
}

/// A soft surface. `highlighted` lifts it one step (for the thing that needs attention now).
struct Card<Content: View>: View {
    var highlighted = false
    var padding: CGFloat = 12
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Q.radius, style: .continuous)
                    .fill(highlighted ? Q.surfaceHover : Q.surface)
            )
            .overlay {
                if highlighted {
                    RoundedRectangle(cornerRadius: Q.radius, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 1)
                }
            }
    }
}

// MARK: - Activity

/// Recording indicator: a red dot that breathes slowly (static with Reduce Motion).
struct RecordingDot: View {
    var size: CGFloat = 7
    var color: Color = Q.recording

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .opacity(dimmed ? 0.4 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { dimmed = true }
            }
            .accessibilityHidden(true)
    }
}

/// Indeterminate progress: a thin white arc.
struct Spinner: View {
    var size: CGFloat = 14
    var color: Color = Q.textSecondary

    @State private var rotating = false

    var body: some View {
        Circle()
            .trim(from: 0.12, to: 0.78)
            .stroke(color, style: StrokeStyle(lineWidth: max(1.5, size / 8), lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(rotating ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { rotating = true }
            }
            .accessibilityLabel("Yükleniyor")
    }
}

/// Bars that follow the current input level (0...1). Without Reduce Motion they wobble a little
/// so silence and speech look different at a glance.
struct WaveformBars: View {
    var level: Float
    var bars = 4
    var height: CGFloat = 14
    var color: Color = Q.text

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<bars, id: \.self) { index in
                    let wobble = reduceMotion ? 1 : (sin(t * 9 + Double(index) * 1.7) + 1) / 2
                    let amplitude = CGFloat(min(1, max(0.12, Double(level) * 1.6 * (0.45 + 0.55 * wobble))))
                    Capsule()
                        .fill(color)
                        .frame(width: 2, height: max(3, height * amplitude))
                }
            }
            .frame(height: height)
        }
        .accessibilityHidden(true)
    }
}

struct LevelMeter: View {
    let label: String
    let level: Float
    var color: Color = Q.text

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(Q.Font.caption)
                .foregroundStyle(Q.textSecondary)
                .frame(width: 76, alignment: .leading)
                .lineLimit(1)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Q.surface)
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * CGFloat(min(1, max(0, level * 1.5))))
                        .animation(.easeOut(duration: 0.12), value: level)
                }
            }
            .frame(height: 3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

// MARK: - Formatting

enum Fmt {
    static func clock(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        if minutes < 60 { return "\(minutes) dk" }
        return "\(minutes / 60) sa \(minutes % 60) dk"
    }

    static let dayTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "d MMM, HH:mm"
        return formatter
    }()

    static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    static func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

extension View {
    /// Indicator-free vertical scroll container used by long screens.
    func qullaqScroll() -> some View {
        ScrollView(.vertical, showsIndicators: false) { self }
    }
}
