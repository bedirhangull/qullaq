//
//  GreetingView.swift
//  Qullaq
//
//  The welcome card (design/QullaqPanel.dc.html, "Karşılama kartı"): the notch drops down
//  with it when a meeting starts or another app opens the microphone. Static logo, "Selam 👋",
//  the meeting, "Dinle" / "Ortamı dinle" / "Şimdi değil", and an 8 s line counting down to
//  the card folding back into the notch.
//

import SwiftUI

struct GreetingView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var watcher = AppEnvironment.shared.meetingWatcher

    var body: some View {
        if let prompt = watcher.prompt {
            WelcomeCard(
                prompt: prompt,
                listen: { watcher.accept() },
                listenRoom: { watcher.accept(mode: .room) },
                notNow: {
                    watcher.dismiss()
                    viewModel.close()
                }
            )
        } else {
            // The prompt expired or was answered while the panel stayed open.
            Text("Şu an dinlenecek bir toplantı yok.")
                .qText(QTokens.Typography.body)
                .foregroundStyle(QTokens.Text.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The card's content, separate from the watcher so it can be previewed and snapshotted.
struct WelcomeCard: View {
    let prompt: MeetingPrompt
    var listen: () -> Void = {}
    var listenRoom: () -> Void = {}
    var notNow: () -> Void = {}

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: QTokens.Space.xl) {
                header
                meeting
                actions
                Spacer(minLength: 0)
            }
            QCountdownLine(start: prompt.shownAt, end: prompt.cardClosesAt)
        }
    }

    private var header: some View {
        HStack(spacing: QTokens.Space.lx) {
            QPixelLogo(size: QTokens.Size.logoWelcome)
                .frame(width: QTokens.Size.logoWelcomeTile, height: QTokens.Size.logoWelcomeTile)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: QTokens.Space.xxs + 1) {
                Text(prompt.title)
                    .qText(QTokens.Typography.greeting)
                    .foregroundStyle(QTokens.Text.primary)
                Text(prompt.subtitle)
                    .qText(QTokens.Typography.body)
                    .foregroundStyle(QTokens.Text.secondary)
                    .lineLimit(1)
            }
        }
    }

    /// The calendar meeting (title, time · service, people) or, without one, which app has the mic.
    private var meeting: some View {
        HStack(spacing: QTokens.Space.l) {
            (prompt.event == nil ? QIcon.mic : QIcon.calendar).image(size: QTokens.Size.iconLarge)
                .foregroundStyle(QTokens.Palette.speakerMe)
                .frame(width: QTokens.Size.iconTile, height: QTokens.Size.iconTile)
                .background(RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous).fill(QTokens.Fill.primaryTint))
            VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                Text(prompt.event?.title ?? prompt.detail)
                    .qText(QTokens.Typography.bodyStrong)
                    .foregroundStyle(QTokens.Text.primary)
                    .lineLimit(1)
                if let event = prompt.event {
                    Text(MeetingPrompt.eventLine(event))
                        .qText(QTokens.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(QTokens.Text.meta)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let event = prompt.event, !event.attendees.isEmpty {
                HStack(spacing: QTokens.Space.m) {
                    QAvatarStack(names: event.attendees.map(\.name), limit: 2)
                    Text(event.attendeeSummary)
                        .qText(QTokens.Typography.callout)
                        .foregroundStyle(QTokens.Text.secondary)
                        .lineLimit(1)
                }
                .fixedSize()
            }
        }
        .padding(.vertical, QTokens.Space.ml)
        .padding(.horizontal, QTokens.Space.l)
        .background(QCardBackground())
    }

    private var actions: some View {
        HStack(spacing: QTokens.Space.m) {
            Button(action: listen) {
                QIcon.mic.image(size: QTokens.Size.iconMedium)
                Text("Dinle")
            }
            .buttonStyle(QPrimaryButtonStyle(fullWidth: true))
            .keyboardShortcut(.defaultAction)
            Button(action: listenRoom) {
                QIcon.waveform.image(size: QTokens.Size.iconMedium)
                Text("Ortamı dinle")
            }
            .buttonStyle(.qSecondary)
            Button("Şimdi değil", action: notNow)
                .buttonStyle(.qTertiary)
        }
    }
}
