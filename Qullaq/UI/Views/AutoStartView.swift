//
//  AutoStartView.swift
//  Qullaq
//
//  The auto-record countdown: a calendar meeting started, Qullaq starts listening in 5 s unless
//  cancelled. A temporary look in the current design language; it gets redone together with
//  the welcome card.
//

import SwiftUI

struct AutoStartView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var watcher = AppEnvironment.shared.meetingWatcher

    var body: some View {
        if let countdown = watcher.autoStart {
            ZStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: QTokens.Space.xl) {
                    HStack(spacing: QTokens.Space.lx) {
                        QPixelLogo(size: QTokens.Size.logoWelcome)
                            .frame(width: QTokens.Size.logoWelcomeTile, height: QTokens.Size.logoWelcomeTile)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: QTokens.Space.xxs + 1) {
                            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                                Text("\(Self.secondsLeft(until: countdown.startsAt, now: context.date)) sn içinde dinlemeye başlıyorum")
                                    .qText(QTokens.Typography.headline)
                                    .monospacedDigit()
                                    .foregroundStyle(QTokens.Text.primary)
                            }
                            Text("\(countdown.event.title) · \(countdown.mode == .meeting ? "mikrofon + sistem sesi" : "yalnızca mikrofon")")
                                .qText(QTokens.Typography.callout)
                                .foregroundStyle(QTokens.Text.secondary)
                                .lineLimit(1)
                        }
                    }
                    HStack(spacing: QTokens.Space.m) {
                        Button("Şimdi başla") { watcher.startAutoRecording() }
                            .buttonStyle(QPrimaryButtonStyle(fullWidth: true))
                            .keyboardShortcut(.defaultAction)
                        Button("İptal") { watcher.cancelAutoRecording() }
                            .buttonStyle(.qSecondary)
                            .keyboardShortcut(.cancelAction)
                    }
                    Spacer(minLength: 0)
                }
                QCountdownLine(start: countdown.startsAt.addingTimeInterval(-AutoRecordPolicy.countdown), end: countdown.startsAt)
            }
        } else {
            Text("Şu an başlayan bir toplantı yok.")
                .qText(QTokens.Typography.body)
                .foregroundStyle(QTokens.Text.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    static func secondsLeft(until date: Date, now: Date) -> Int {
        max(0, Int(date.timeIntervalSince(now).rounded(.up)))
    }
}
