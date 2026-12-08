//
//  QLiveWave.swift
//  Qullaq
//
//  The live card's two-lane waveform ("Ben" above, "Karşı taraf" below), redrawn at 60 fps.
//  Each lane keeps a real history of its level that flows right to left: the level is eased
//  with a fast attack and a slow release, each bar holds the loudest moment of 50 ms, and the
//  bars slide continuously instead of jumping a bar at a time. Silence is a thin baseline;
//  speech moves visibly. Before 2026-12-07 the history was sampled at 16 Hz with one symmetric
//  smoothing factor, every bar kept 18% height, and a fixed sine envelope shaped the bars.
//

import SwiftUI

/// The waveform maths, pure so they are unit-tested.
enum WaveMath {
    /// One-pole smoothing toward `target` over `dt` seconds: time constant `attack` when rising,
    /// `release` when falling.
    static func smoothed(previous: Double, target: Double, dt: Double, attack: Double, release: Double) -> Double {
        guard dt > 0 else { return previous }
        let tau = target > previous ? attack : release
        let coefficient = 1 - exp(-dt / max(tau, 0.0001))
        return previous + (target - previous) * coefficient
    }

    /// Bar height for a level (0…1): the baseline in silence, the lane's height at full scale.
    static func barHeight(level: Double, height: CGFloat, baseline: CGFloat, gain: Double) -> CGFloat {
        let scaled = min(1, max(0, level) * gain)
        return max(baseline, height * CGFloat(scaled))
    }
}

/// One lane's level history.
struct WaveHistory: Equatable {
    let count: Int
    let column: TimeInterval
    /// Finished bars, oldest first.
    private(set) var columns: [Double]
    /// The eased level right now.
    private(set) var level: Double = 0
    /// Loudest eased level inside the bar being filled.
    private(set) var columnPeak: Double = 0
    /// How far (0..<1) the bar being filled is: the slide offset.
    private(set) var phase: Double = 0

    init(count: Int, column: TimeInterval = QTokens.Motion.waveColumn) {
        self.count = count
        self.column = column
        columns = Array(repeating: 0, count: count)
    }

    /// Advances by `dt` seconds toward `target`. Long gaps (the panel was hidden) are capped so
    /// the history does not race.
    mutating func advance(
        toward target: Double,
        dt: Double,
        attack: Double = QTokens.Motion.waveAttack,
        release: Double = QTokens.Motion.waveRelease
    ) {
        var remaining = min(max(0, dt), 0.25)
        let step = 1.0 / 240
        while remaining > 0 {
            let slice = min(step, remaining)
            remaining -= slice
            level = WaveMath.smoothed(previous: level, target: target, dt: slice, attack: attack, release: release)
            columnPeak = max(columnPeak, level)
            phase += slice / column
            if phase >= 1 {
                phase -= 1
                columns.removeFirst()
                columns.append(columnPeak)
                columnPeak = level
            }
        }
    }

    /// The bar still being filled, shown at the right edge as it slides in.
    var leadingBar: Double { columnPeak }
}

/// Owned by the live view; advanced from the TimelineView each frame (not published, so a
/// frame never invalidates the rest of the view).
@MainActor
final class LiveWaveModel: ObservableObject {
    private(set) var me = WaveHistory(count: QTokens.Size.liveWaveBars)
    private(set) var them = WaveHistory(count: QTokens.Size.liveWaveBars)
    private var last: Date?

    func frame(at date: Date, me meLevel: Float, them themLevel: Float) {
        let dt = last.map { date.timeIntervalSince($0) } ?? 0
        last = date
        me.advance(toward: Double(meLevel), dt: dt)
        them.advance(toward: Double(themLevel), dt: dt)
    }
}

struct QLiveWave: View {
    @ObservedObject var model: LiveWaveModel
    /// Current levels (0…1, dB-scaled), read every frame.
    let levels: () -> [TranscriptSource: Float]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Reduce Motion: no sliding history; four updates a second, all bars at the current level.
        TimelineView(reduceMotion ? .periodic(from: .now, by: 0.25) : .periodic(from: .now, by: QTokens.Motion.waveFrame)) { context in
            let current = levels()
            let _ = model.frame(at: context.date, me: current[.me] ?? 0, them: current[.them] ?? 0)
            let laneHeight = (QTokens.Size.liveWaveHeight - QTokens.Size.liveWaveLaneGap) / 2
            VStack(spacing: QTokens.Size.liveWaveLaneGap) {
                lane(model.me, color: QTokens.Palette.speakerMe, height: laneHeight, fromBottom: true)
                lane(model.them, color: QTokens.Palette.speakerThem, height: laneHeight, fromBottom: false)
            }
        }
        .frame(width: CGFloat(QTokens.Size.liveWaveBars) * pitch - QTokens.Size.liveWaveGap, height: QTokens.Size.liveWaveHeight)
        .accessibilityElement()
        .accessibilityLabel("Ses seviyesi: Ben ve Karşı taraf")
    }

    private var pitch: CGFloat { QTokens.Size.liveWaveBarWidth + QTokens.Size.liveWaveGap }

    private func lane(_ history: WaveHistory, color: Color, height: CGFloat, fromBottom: Bool) -> some View {
        Canvas { context, size in
            let barWidth = QTokens.Size.liveWaveBarWidth
            let count = history.count
            let slide = reduceMotion ? 0 : CGFloat(history.phase) * pitch
            let bars = history.columns + [history.leadingBar]
            for (index, value) in bars.enumerated() {
                let level = reduceMotion ? history.level : value
                let x = CGFloat(index) * pitch - slide
                guard x > -barWidth, x < size.width else { continue }
                let barHeight = WaveMath.barHeight(
                    level: level, height: height, baseline: QTokens.Size.liveWaveBaseline, gain: QTokens.Motion.waveLiveGain
                )
                let y = fromBottom ? size.height - barHeight : 0
                let fade = min(1, max(0, Double(x / pitch) / QTokens.Motion.waveFadeBars))
                let bar = Path(roundedRect: CGRect(x: x, y: y, width: barWidth, height: barHeight), cornerRadius: min(barWidth, barHeight) / 2)
                context.fill(bar, with: .color(color.opacity(index == count ? fade * 0.9 : fade)))
            }
        }
        .frame(height: height)
    }
}
