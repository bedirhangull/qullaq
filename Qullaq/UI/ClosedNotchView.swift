//
//  ClosedNotchView.swift
//  Qullaq
//
//  The closed notch's two wings (design/QullaqPanel.dc.html, closed states). Content lives
//  only on the wings: nothing is drawn over the hardware notch in the middle, where the
//  camera is.
//

import SwiftUI

struct ClosedNotchView: View {
    let state: ClosedNotchState
    /// Width of the hardware notch between the wings.
    let hardwareWidth: CGFloat
    let height: CGFloat
    /// When the current recording started (timer).
    let recordingStart: Date
    /// Current input level 0…1 for the mini wave (loudest of mic and system audio).
    let level: () -> Float

    var body: some View {
        HStack(spacing: 0) {
            wing(alignment: .leading) { leading }
            Color.clear.frame(width: hardwareWidth)
            wing(alignment: .trailing) { trailing }
        }
        .frame(height: height)
        .accessibilityElement(children: .combine)
    }

    private var inset: CGFloat {
        state.kind == .detected ? QTokens.Panel.detectedContentInset : QTokens.Panel.closedContentInset
    }

    private func wing<Content: View>(alignment: Alignment, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(alignment == .leading ? .leading : .trailing, inset)
            .frame(width: state.wing, height: height, alignment: alignment)
            .clipped()
    }

    // MARK: Left wing

    @ViewBuilder
    private var leading: some View {
        switch state {
        case .recording:
            HStack(spacing: QTokens.Space.m) {
                QPulseDot()
                TimelineView(.periodic(from: recordingStart, by: 1)) { context in
                    QTimerText(
                        seconds: Int(context.date.timeIntervalSince(recordingStart)),
                        style: QTokens.Typography.timerSmall,
                        separatorColor: QTokens.Text.primary
                    )
                    .foregroundStyle(QTokens.Text.primary)
                }
            }
        case .processing(let step):
            HStack(spacing: QTokens.Size.statusMarkGap) {
                QSpinner(size: QTokens.Size.spinner)
                if let step {
                    Text(ClosedNotchState.stepText(step))
                        .qText(QTokens.Typography.monoMedium)
                        .foregroundStyle(QTokens.Text.rowLabel)
                        .contentTransition(.numericText())
                        .animation(QTokens.Motion.digits, value: step)
                        .accessibilityLabel("Adım \(step) / \(ClosedNotchState.processingStepCount)")
                }
            }
        case .done:
            StatusMark(icon: .check, tint: QTokens.Palette.success, fill: QTokens.Fill.successMark, text: "Bitti")
        case .failed:
            StatusMark(icon: .close, tint: QTokens.Palette.error, fill: QTokens.Fill.errorMark, text: "Hata")
        case .idle, .detected:
            EmptyView()
        }
    }

    // MARK: Right wing

    @ViewBuilder
    private var trailing: some View {
        switch state {
        case .detected, .processing, .failed:
            QPixelLogo(size: QTokens.Size.logoNotch)
        case .recording:
            HStack(spacing: QTokens.Space.m) {
                ClosedMiniWave(level: level)
                QPixelLogo(size: QTokens.Size.logoNotch)
            }
        case .done(let summary):
            // The spec's "6 task · Notion" is wider than the wing; fall back to "6 task" rather
            // than draw over the camera.
            ViewThatFits(in: .horizontal) {
                ForEach(ClosedNotchState.doneDetails(summary), id: \.self) { text in
                    Text(text)
                        .qText(QTokens.Typography.callout)
                        .foregroundStyle(QTokens.Text.secondary)
                        .fixedSize()
                }
            }
        case .idle:
            EmptyView()
        }
    }
}

/// A 16 pt tinted circle with a glyph, then a short semibold word ("Bitti", "Hata").
private struct StatusMark: View {
    let icon: QIcon
    let tint: Color
    let fill: Color
    let text: String

    var body: some View {
        HStack(spacing: QTokens.Size.statusMarkGap) {
            icon.image(size: QTokens.Size.statusMarkGlyph, weight: .bold)
                .foregroundStyle(tint)
                .frame(width: QTokens.Size.statusMark, height: QTokens.Size.statusMark)
                .background(Circle().fill(fill))
            Text(text)
                .qText(QTokens.Typography.calloutStrong)
                .foregroundStyle(QTokens.Text.primary)
                .fixedSize()
        }
    }
}

/// The 7-bar wave fed with the live level, sampled at 16 Hz.
private struct ClosedMiniWave: View {
    let level: () -> Float
    @StateObject private var history = QLevelHistory(count: QTokens.Size.miniWaveBars)
    private let tick = Timer.publish(every: 1.0 / 16, on: .main, in: .common).autoconnect()

    var body: some View {
        QMiniWaveform(level: history)
            .onReceive(tick) { _ in history.push(level()) }
    }
}
