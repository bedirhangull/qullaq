//
//  GreetingView.swift
//  Qullaq
//
//  The card the notch drops down with when a meeting starts or another app opens the mic:
//  a listening ear, a warm (or, for non-meeting apps, softer) line, "Dinle" / "Şimdi değil",
//  and a thin line counting down to the card closing itself.
//

import SwiftUI

struct GreetingView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var watcher = AppEnvironment.shared.meetingWatcher

    var body: some View {
        if let prompt = watcher.prompt {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    ListeningEar(warm: prompt.isWarm)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(prompt.headline)
                            .font(Q.Font.headline)
                            .foregroundStyle(Q.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(prompt.detail)
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button("Şimdi değil") {
                        watcher.dismiss()
                        viewModel.close()
                    }
                    .buttonStyle(PlainTextButtonStyle())
                    Button("Dinle") { watcher.accept() }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .keyboardShortcut(.defaultAction)
                }

                CountdownLine(start: prompt.shownAt, end: prompt.expiresAt)
            }
            .padding(.horizontal, 4)
        } else {
            // The prompt expired or was answered while the panel stayed open.
            Text("Şu an dinlenecek bir toplantı yok.")
                .font(Q.Font.body)
                .foregroundStyle(Q.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The pixel ear "leaning in": sound arcs reach it one after another and it gently grows, the
/// "kulağım sende" signal. Still with Reduce Motion.
private struct ListeningEar: View {
    var warm: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 3) {
            if reduceMotion {
                arcs(phase: 1)
                EarGlyph(size: 26)
            } else {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    let phase = (t.truncatingRemainder(dividingBy: 1.6)) / 1.6
                    HStack(spacing: 3) {
                        arcs(phase: phase)
                        EarGlyph(size: 26)
                            .scaleEffect(1 + 0.05 * sin(phase * 2 * .pi), anchor: .leading)
                    }
                }
            }
        }
        .frame(width: 44, height: 30)
        .accessibilityHidden(true)
    }

    /// Three arcs left of the ear; each lights up as the "sound" passes it.
    private func arcs(phase: Double) -> some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                let center = Double(index) / 3
                let distance = abs(phase - center)
                let lit = max(0, 1 - distance * 3)
                Arc()
                    .stroke(warm ? Q.accent : Q.textSecondary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .frame(width: 3, height: CGFloat(6 + index * 3))
                    .opacity(0.25 + 0.75 * lit)
            }
        }
    }
}

/// A ")" shaped arc pointing at the ear.
private struct Arc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.minX, y: rect.midY),
            radius: rect.height / 2,
            startAngle: .degrees(-50),
            endAngle: .degrees(50),
            clockwise: false
        )
        return path
    }
}

/// A hairline that shrinks from full width to nothing between `start` and `end`.
private struct CountdownLine: View {
    let start: Date
    let end: Date

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let total = max(end.timeIntervalSince(start), 0.001)
            let remaining = min(max(end.timeIntervalSince(context.date) / total, 0), 1)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Q.hairline)
                    Capsule().fill(Q.textTertiary)
                        .frame(width: proxy.size.width * remaining)
                }
            }
            .frame(height: 2)
        }
        .accessibilityLabel("Kart kendiliğinden kapanacak")
    }
}
