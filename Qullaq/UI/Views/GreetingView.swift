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

/// The static pixel logo (36 pt), as in the spec's welcome card. `warm` is kept for callers;
/// the logo itself never animates.
private struct ListeningEar: View {
    var warm: Bool

    var body: some View {
        QPixelLogo(size: QTokens.Size.logoWelcome)
            .frame(width: QTokens.Size.logoWelcomeTile, height: QTokens.Size.logoWelcomeTile)
            .accessibilityHidden(true)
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
