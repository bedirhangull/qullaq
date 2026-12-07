//
//  QActivity.swift
//  Qullaq
//
//  Things that move: spinner, pulse dot, waveforms (fed by real audio levels), rolling timer,
//  caret, countdown line. Each one honors Reduce Motion.
//

import SwiftUI

// MARK: - Spinner

/// A thin ring with a violet arc, one eased turn per 0.8 s.
struct QSpinner: View {
    var size: CGFloat = QTokens.Size.spinner
    var color: Color = QTokens.Palette.primaryLight

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let period = QTokens.Motion.spinnerPeriod
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
            // Each turn eases in and out (spec: cubic-bezier(.5,.15,.5,.85)); no linear motion.
            let turn = 0.5 - 0.5 * cos(t * .pi)
            ZStack {
                Circle().stroke(QTokens.Fill.spinnerTrack, lineWidth: QTokens.Stroke.spinner)
                Circle()
                    .trim(from: 0, to: QTokens.Size.spinnerArc)
                    .stroke(color, style: StrokeStyle(lineWidth: QTokens.Stroke.spinner, lineCap: .round))
                    .rotationEffect(.degrees(reduceMotion ? QTokens.Size.spinnerRestAngle : turn * 360))
            }
            .padding(QTokens.Stroke.spinner / 2)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Yükleniyor")
    }
}

// MARK: - Pulse dot

/// The 8 pt "recording" dot: a light core breathing and a ring spreading out every 1.6 s.
/// With Reduce Motion the dot stands still.
struct QPulseDot: View {
    var size: CGFloat = QTokens.Size.pulseDot
    /// The live header only spreads the ring; the core stays still.
    var pulsesCore = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let period = QTokens.Motion.pulsePeriod
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
            let breathe = 0.5 - 0.5 * cos(t * 2 * .pi) // 0 → 1 → 0
            let ringT = 1 - pow(1 - t, 3)               // strong ease-out
            ZStack {
                if !reduceMotion {
                    Circle()
                        .fill(QTokens.Palette.primary)
                        .scaleEffect(QTokens.Motion.ringStartScale + (QTokens.Size.pulseRingScale - QTokens.Motion.ringStartScale) * ringT)
                        .opacity(QTokens.Motion.ringStartOpacity * (1 - ringT))
                }
                Circle()
                    .fill(QTokens.Palette.primaryLight)
                    .shadow(color: QTokens.Gradient.pulseGlow, radius: QTokens.Gradient.pulseGlowRadius)
                    .scaleEffect(pulsesCore && !reduceMotion ? 1 - (1 - QTokens.Motion.pulseMinScale) * breathe : 1)
                    .opacity(pulsesCore && !reduceMotion ? 1 - (1 - QTokens.Motion.pulseMinOpacity) * breathe : 1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Kayıtta")
    }
}

// MARK: - Waveform

/// Keeps a short history of a level (0…1) and smooths it, for bar waveforms.
@MainActor
final class QLevelHistory: ObservableObject {
    @Published private(set) var values: [CGFloat]
    private var smoothed: CGFloat = 0

    init(count: Int) {
        values = Array(repeating: 0, count: count)
    }

    /// Adds a new level, eased toward the previous one so bars don't jitter.
    func push(_ level: Float) {
        let target = CGFloat(max(0, min(1, level)))
        smoothed += (target - smoothed) * CGFloat(QTokens.Motion.waveSmoothing)
        values.removeFirst()
        values.append(smoothed)
    }

    func reset() {
        smoothed = 0
        values = Array(repeating: 0, count: values.count)
    }
}

/// Bars drawn from a level history. `anchor` sets where bars grow from.
struct QBarWave: View {
    enum Anchor { case center, bottom, top }

    let values: [CGFloat]
    var color: Color
    var height: CGFloat
    var barWidth: CGFloat
    var gap: CGFloat
    var anchor: Anchor = .center
    var active = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Canvas { context, size in
            let count = values.count
            let level = values.last ?? 0
            for index in 0..<count {
                // Reduce Motion: one steady level bar instead of a moving history.
                let raw = reduceMotion ? level : values[index]
                let envelope = QTokens.Size.waveEnvelopeBase + QTokens.Size.waveEnvelopeDepth * pow(sin((CGFloat(index) + 0.5) / CGFloat(count) * .pi), QTokens.Size.waveEnvelopeCurve)
                let amplitude = active ? max(QTokens.Size.waveFloor, min(1, raw * QTokens.Size.waveGain) * envelope) : QTokens.Size.waveRestScale
                let barHeight = max(QTokens.Size.waveMinBar, height * amplitude)
                let x = CGFloat(index) * (barWidth + gap)
                let y: CGFloat
                switch anchor {
                case .center: y = (size.height - barHeight) / 2
                case .bottom: y = size.height - barHeight
                case .top: y = 0
                }
                let bar = Path(roundedRect: CGRect(x: x, y: y, width: barWidth, height: barHeight), cornerRadius: barWidth / 2)
                context.fill(bar, with: .color(color.opacity(active ? 1 : QTokens.Size.waveRestOpacity)))
            }
        }
        .frame(width: CGFloat(values.count) * (barWidth + gap) - gap, height: height)
        .accessibilityHidden(true)
    }
}

/// The live card's two lanes: "Ben" (mic) above, "Karşı taraf" (system audio) below, each
/// fed by its real level.
struct QDualWaveform: View {
    @ObservedObject var me: QLevelHistory
    @ObservedObject var them: QLevelHistory
    var active = true

    var body: some View {
        let laneHeight = (QTokens.Size.liveWaveHeight - QTokens.Size.liveWaveLaneGap) / 2
        VStack(spacing: QTokens.Size.liveWaveLaneGap) {
            QBarWave(values: me.values, color: QTokens.Palette.speakerMe, height: laneHeight,
                     barWidth: QTokens.Size.liveWaveBarWidth, gap: QTokens.Size.liveWaveGap, anchor: .bottom, active: active)
            QBarWave(values: them.values, color: QTokens.Palette.speakerThem, height: laneHeight,
                     barWidth: QTokens.Size.liveWaveBarWidth, gap: QTokens.Size.liveWaveGap, anchor: .top, active: active)
        }
        .accessibilityElement()
        .accessibilityLabel("Ses seviyesi: Ben ve Karşı taraf")
    }
}

/// The closed notch's 7-bar mini wave.
struct QMiniWaveform: View {
    @ObservedObject var level: QLevelHistory
    var active = true

    var body: some View {
        QBarWave(values: level.values, color: QTokens.Palette.primaryLight, height: QTokens.Size.miniWaveHeight,
                 barWidth: QTokens.Size.miniWaveBarWidth, gap: QTokens.Size.miniWaveGap, anchor: .center, active: active)
    }
}

// MARK: - Timer

/// "mm:ss" where only the changing digits roll (numericText). Reduce Motion: plain swap.
struct QTimerText: View {
    let seconds: Int
    var style: QTokens.TextStyle = QTokens.Typography.timerLarge
    var separatorColor: Color = QTokens.Text.tertiary

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func format(_ seconds: Int) -> (minutes: String, seconds: String) {
        let total = max(0, seconds)
        return (String(format: "%02d", total / 60), String(format: "%02d", total % 60))
    }

    var body: some View {
        let parts = Self.format(seconds)
        HStack(spacing: 0) {
            Text(parts.minutes)
            Text(":").foregroundStyle(separatorColor)
            Text(parts.seconds)
        }
        .qText(style)
        .contentTransition(reduceMotion ? .identity : .numericText(countsDown: false))
        .animation(reduceMotion ? nil : QTokens.Motion.digits, value: seconds)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(seconds / 60) dakika \(seconds % 60) saniye")
    }
}

// MARK: - Caret and countdown

/// The blinking caret after a line that is still being written.
struct QCaret: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let period = QTokens.Motion.caretPeriod
            let on = reduceMotion || context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) < period / 2
            RoundedRectangle(cornerRadius: QTokens.Size.caretWidth / 2)
                .fill(QTokens.Palette.primaryLight)
                .frame(width: QTokens.Size.caretWidth, height: QTokens.Size.caretHeight)
                .opacity(on ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// The welcome card's 2 pt line shrinking at constant speed until `end` (the one linear motion).
struct QCountdownLine: View {
    let start: Date
    let end: Date

    var body: some View {
        TimelineView(.animation) { context in
            let total = max(end.timeIntervalSince(start), 0.001)
            let remaining = min(max(end.timeIntervalSince(context.date) / total, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(QTokens.Fill.countdownTrack)
                Capsule().fill(QTokens.Gradient.progress)
                    .scaleEffect(x: remaining, y: 1, anchor: .leading)
            }
        }
        .frame(height: QTokens.Stroke.progress)
        .accessibilityLabel("Kart kendiliğinden kapanacak")
    }
}

/// A 2 pt gradient progress line (processing card).
struct QProgressLine: View {
    let fraction: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(QTokens.Gradient.progress)
                .frame(width: proxy.size.width * min(max(fraction, 0), 1))
                .shadow(color: QTokens.Gradient.progressGlow, radius: QTokens.Gradient.progressGlowRadius)
                .animation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.progress, value: fraction)
        }
        .frame(height: QTokens.Stroke.progress)
        .accessibilityValue("%\(Int(fraction * 100))")
    }
}
