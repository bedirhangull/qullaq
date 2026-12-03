//
//  Components.swift
//  Qullaq
//
//  Small purple building blocks shared by every screen.
//

import SwiftUI

// MARK: - Wordmark

/// Pixel ear + pixel "qullaq", filled with the purple linear gradient over a one-pixel
/// deep-purple drop shadow (the 16-bit look of the app icon).
struct QullaqWordmark: View {
    var size: CGFloat = 15

    private static let rows = PixelArt.word("qullaq")

    var body: some View {
        let pixel = PixelArt.pixelSize(fitting: size, rows: 7)
        HStack(spacing: pixel * 3) {
            EarGlyph(size: size)
            ZStack(alignment: .topLeading) {
                PixelShape(rows: Self.rows)
                    .fill(Q.purpleDeep)
                    .offset(x: pixel, y: pixel)
                PixelShape(rows: Self.rows)
                    .fill(Q.gradient)
            }
            .frame(
                width: CGFloat(PixelArt.width(Self.rows)) * pixel,
                height: CGFloat(Self.rows.count) * pixel
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Qullaq")
    }
}

/// The pixel ear in the purple gradient; pulses while `animating`.
struct EarGlyph: View {
    var size: CGFloat = 14
    var animating = false

    @State private var dimmed = false

    var body: some View {
        let rows = size >= 20 ? PixelArt.earLarge : PixelArt.earSmall
        let pixel = PixelArt.pixelSize(fitting: size, rows: rows.count)
        PixelShape(rows: rows)
            .fill(Q.gradient)
            .frame(width: CGFloat(PixelArt.width(rows)) * pixel, height: CGFloat(rows.count) * pixel)
            .shadow(color: Q.purple.opacity(0.9), radius: animating ? 6 : 3)
            .opacity(dimmed ? 0.45 : 1)
            .onAppear { setPulse(animating) }
            .onChange(of: animating) { _, isAnimating in setPulse(isAnimating) }
    }

    private func setPulse(_ on: Bool) {
        if on {
            withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) { dimmed = true }
        } else {
            withAnimation(Q.quick) { dimmed = false }
        }
    }
}

// MARK: - Buttons

struct PurpleButtonStyle: ButtonStyle {
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 10 : 16)
            .padding(.vertical, compact ? 6 : 10)
            .background(
                Capsule().fill(Q.gradient)
            )
            .overlay(Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .shadow(color: Q.purple.opacity(configuration.isPressed ? 0.3 : 0.65), radius: configuration.isPressed ? 4 : 10)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Q.quick, value: configuration.isPressed)
    }
}

struct GhostButtonStyle: ButtonStyle {
    var compact = false
    var tint: Color = Q.text

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 11 : 12, weight: .semibold, design: .rounded))
            .foregroundStyle(tint.opacity(configuration.isPressed ? 0.6 : 0.9))
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 5 : 8)
            .background(Capsule().fill(Q.card))
            .overlay(Capsule().strokeBorder(Q.hairline, lineWidth: 1))
            .animation(Q.quick, value: configuration.isPressed)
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
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(active ? Q.purpleHot : Q.text.opacity(hovering ? 0.85 : 0.5))
                .frame(width: 24, height: 24)
                .background(Circle().fill(active ? Q.purple.opacity(0.18) : (hovering ? Q.cardHover : .clear)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
        .accessibilityLabel(help)
    }
}

// MARK: - Chips & labels

struct Chip: View {
    let text: String
    var color: Color = Q.purpleHot
    var filled = false

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(filled ? .white : color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(filled ? AnyShapeStyle(Q.gradient) : AnyShapeStyle(color.opacity(0.14))))
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(text.uppercased())
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Q.purpleHot.opacity(0.9))
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Q.textFaint)
            }
        }
    }
}

struct Card<Content: View>: View {
    var highlighted = false
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(highlighted ? Q.purple.opacity(0.12) : Q.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(highlighted ? Q.purple.opacity(0.55) : Q.hairline, lineWidth: 1)
            )
    }
}

// MARK: - Activity

struct PulsingDot: View {
    var color: Color = Q.purpleHot
    var size: CGFloat = 8
    @State private var pulse = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .shadow(color: color, radius: pulse ? 6 : 2)
            .scaleEffect(pulse ? 1.0 : 0.75)
            .opacity(pulse ? 1 : 0.7)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

struct PurpleSpinner: View {
    var size: CGFloat = 14
    @State private var rotating = false

    var body: some View {
        Circle()
            .trim(from: 0.1, to: 0.8)
            .stroke(Q.gradient, style: StrokeStyle(lineWidth: max(1.5, size / 7), lineCap: .round))
            .frame(width: size, height: size)
            .rotationEffect(.degrees(rotating ? 360 : 0))
            .onAppear {
                withAnimation(.linear(duration: 0.8).repeatForever(autoreverses: false)) {
                    rotating = true
                }
            }
    }
}

/// Bars that dance with the current input level (0...1).
struct WaveformBars: View {
    var level: Float
    var bars = 4
    var height: CGFloat = 14
    var color: Color = Q.purpleHot

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<bars, id: \.self) { index in
                    let wobble = (sin(t * 9 + Double(index) * 1.7) + 1) / 2
                    let amplitude = CGFloat(min(1, max(0.08, Double(level) * 1.6 * (0.45 + 0.55 * wobble))))
                    Capsule()
                        .fill(color)
                        .frame(width: 2.5, height: max(3, height * amplitude))
                }
            }
            .frame(height: height)
        }
    }
}

struct LevelMeter: View {
    let label: String
    let level: Float
    let color: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .frame(width: 70, alignment: .leading)
                .lineLimit(1)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Q.card)
                    Capsule()
                        .fill(color)
                        .frame(width: proxy.size.width * CGFloat(min(1, max(0, level * 1.5))))
                        .shadow(color: color.opacity(0.8), radius: 4)
                        .animation(.easeOut(duration: 0.12), value: level)
                }
            }
            .frame(height: 5)
        }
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
    /// Thin purple scrollbar-free scroll container used by long screens.
    func qullaqScroll() -> some View {
        ScrollView(.vertical, showsIndicators: false) { self }
    }
}
