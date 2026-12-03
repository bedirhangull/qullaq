//
//  HomeView.swift
//  Qullaq
//
//  Home (not in the spec, whose idle click opens history): the same content as before in the
//  redesign's language. A failure or meeting prompt on top, the next meeting as the welcome
//  card's meeting row, "Toplantıyı dinle" / "Ortamı dinle", the setup row while something is
//  missing, and the last three meetings as history rows.
//

import SwiftUI

struct HomeView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var watcher = AppEnvironment.shared.meetingWatcher
    @ObservedObject private var calendar = AppEnvironment.shared.calendar
    @ObservedObject private var store = AppEnvironment.shared.store
    @ObservedObject private var claude = AppEnvironment.shared.claude
    @ObservedObject private var linear = AppEnvironment.shared.linear
    @ObservedObject private var notion = AppEnvironment.shared.notion
    @ObservedObject private var whisper = AppEnvironment.shared.whisper

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xl) {
            if let failureMessage {
                failureBanner(failureMessage)
                    .transition(appear)
            }
            Group {
                if let prompt = watcher.prompt {
                    promptCard(prompt)
                } else {
                    meeting
                }
            }
            .transition(appear)
            listenButtons
            if !setupSteps.allSatisfy(\.state.isDone) {
                setupRow
            }
            recentSessions
            Spacer(minLength: 0)
        }
        .animation(QTokens.Motion.fade, value: failureMessage)
        .animation(QTokens.Motion.fade, value: watcher.prompt != nil)
        .qullaqScroll()
    }

    /// Cards that appear in place: fade, plus a hair of scale from the top unless Reduce Motion.
    private var appear: AnyTransition {
        let insertion: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: QTokens.Motion.contentScale, anchor: .top))
        return .asymmetric(insertion: insertion, removal: .opacity.animation(QTokens.Motion.contentOut))
    }

    private var failureMessage: String? {
        if case .failed(let message) = recorder.phase { return message }
        return nil
    }

    // MARK: Failure

    private func failureBanner(_ message: String) -> some View {
        HStack(alignment: .center, spacing: QTokens.Space.l) {
            QIcon.close.image(size: QTokens.Size.statusMarkGlyph, weight: .bold)
                .foregroundStyle(QTokens.Palette.error)
                .frame(width: QTokens.Size.statusMark, height: QTokens.Size.statusMark)
                .background(Circle().fill(QTokens.Fill.errorMark))
            Text(message)
                .qText(QTokens.Typography.callout)
                .foregroundStyle(QTokens.Text.errorBody)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: QTokens.Space.m)
            Button("Kapat") { recorder.dismissFailure() }
                .buttonStyle(.qTertiary)
        }
        .padding(.vertical, QTokens.Space.ml)
        .padding(.horizontal, QTokens.Space.l)
        .background(QCardBackground(fill: QTokens.Fill.errorBox, stroke: QTokens.Fill.errorBoxStroke, highlight: nil))
    }

    // MARK: Prompt

    private func promptCard(_ prompt: MeetingPrompt) -> some View {
        HStack(spacing: QTokens.Space.l) {
            QPixelLogo(size: QTokens.Size.logoNotch)
                .frame(width: QTokens.Size.iconTile, height: QTokens.Size.iconTile)
            VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                Text(prompt.title)
                    .qText(QTokens.Typography.bodyStrong)
                    .foregroundStyle(QTokens.Text.primary)
                Text(prompt.event?.title ?? prompt.detail)
                    .qText(QTokens.Typography.caption)
                    .foregroundStyle(QTokens.Text.meta)
                    .lineLimit(1)
            }
            Spacer(minLength: QTokens.Space.m)
            Button("Şimdi değil") { watcher.dismiss() }
                .buttonStyle(QTertiaryButtonStyle(height: QTokens.Size.buttonHeightSmall))
            // Secondary: "Toplantıyı dinle" below is the screen's one primary and does the same.
            Button("Dinle") { watcher.accept() }
                .buttonStyle(.qSecondarySmall)
        }
        .padding(.vertical, QTokens.Space.ml)
        .padding(.horizontal, QTokens.Space.l)
        .background(QCardBackground())
    }

    // MARK: Meeting

    @ViewBuilder
    private var meeting: some View {
        if let event = calendar.currentOrNextEvent {
            let isLive = event.start <= Date()
            HStack(spacing: QTokens.Space.l) {
                QIcon.calendar.image(size: QTokens.Size.iconLarge)
                    .foregroundStyle(QTokens.Palette.speakerMe)
                    .frame(width: QTokens.Size.iconTile, height: QTokens.Size.iconTile)
                    .background(RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous).fill(QTokens.Fill.primaryTint))
                VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                    HStack(spacing: QTokens.Space.s) {
                        Text(event.title)
                            .qText(QTokens.Typography.bodyStrong)
                            .foregroundStyle(QTokens.Text.primary)
                            .lineLimit(1)
                        if isLive {
                            QStatusTag(text: "Şimdi")
                        }
                    }
                    Text(isLive ? MeetingPrompt.eventLine(event) : "\(Fmt.relative(event.start)) · \(MeetingPrompt.eventLine(event))")
                        .qText(QTokens.Typography.caption)
                        .monospacedDigit()
                        .foregroundStyle(QTokens.Text.meta)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !event.attendees.isEmpty {
                    QAvatarStack(names: event.attendees.map(\.name), limit: 2)
                }
                if let link = event.meetingURL, let url = URL(string: link) {
                    Button("Katıl") { NSWorkspace.shared.open(url) }
                        .buttonStyle(.qSecondarySmall)
                }
            }
            .padding(.vertical, QTokens.Space.ml)
            .padding(.horizontal, QTokens.Space.l)
            .background(QCardBackground())
        } else if calendar.isAuthorized {
            HStack(spacing: QTokens.Space.m) {
                QIcon.calendar.image(size: QTokens.Size.iconSmall)
                    .foregroundStyle(QTokens.Text.tertiary)
                Text(nextEventLine)
                    .qText(QTokens.Typography.callout)
                    .foregroundStyle(QTokens.Text.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, QTokens.Space.xs)
        }
        // Without calendar access the setup row below asks for it.
    }

    private var nextEventLine: String {
        if let next = calendar.nextEvents.first {
            return "Sıradaki: \(next.title) · \(Fmt.dayTime.string(from: next.start))"
        }
        return "Bugün başka toplantı yok."
    }

    // MARK: Listen

    private var listenButtons: some View {
        HStack(spacing: QTokens.Space.m) {
            Button {
                recorder.start(mode: .meeting, event: watcher.prompt?.event ?? calendar.currentOrNextEvent)
            } label: {
                QIcon.mic.image(size: QTokens.Size.iconMedium)
                Text("Toplantıyı dinle")
            }
            .buttonStyle(QPrimaryButtonStyle(fullWidth: true))
            .help("Mikrofon + sistem sesi")

            Button {
                recorder.start(mode: .room, event: calendar.currentOrNextEvent)
            } label: {
                QIcon.waveform.image(size: QTokens.Size.iconMedium)
                Text("Ortamı dinle")
            }
            .buttonStyle(.qSecondary)
            .help("Yüz yüze, yalnızca mikrofon")
        }
    }

    // MARK: Setup

    private var setupSteps: [SetupStep] {
        SetupChecklist.steps(.init(
            claude: claude.status,
            whisper: whisper.state,
            calendarAuthorized: calendar.isAuthorized,
            linearConnected: linear.isConnected,
            notionConfigured: notion.isConfigured
        ))
    }

    /// One row into the setup screen: the first missing step and "n/5 hazır".
    private var setupRow: some View {
        let steps = setupSteps
        let next = steps.first { !$0.optional && !$0.state.isDone } ?? steps.first { !$0.state.isDone }
        return Button { viewModel.show(.setup) } label: {
            HStack(spacing: QTokens.Space.l) {
                QPixelBullet()
                VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                    Text("Kurulumu tamamla")
                        .qText(QTokens.Typography.bodyMedium)
                        .foregroundStyle(QTokens.Text.primary)
                    if let next {
                        Text("Sıradaki: \(next.title)")
                            .qText(QTokens.Typography.callout)
                            .foregroundStyle(QTokens.Text.meta)
                    }
                }
                Spacer(minLength: QTokens.Space.m)
                Text(SetupChecklist.summary(steps))
                    .qText(QTokens.Typography.mono)
                    .foregroundStyle(QTokens.Text.timestamp)
                QIcon.chevronRight.image(size: QTokens.Size.icon)
                    .foregroundStyle(QTokens.Text.chevron)
            }
        }
        .buttonStyle(.qRow)
        .background(QCardBackground())
    }

    // MARK: Recent

    @ViewBuilder
    private var recentSessions: some View {
        if !store.sessions.isEmpty {
            VStack(alignment: .leading, spacing: QTokens.Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    QSectionLabel(text: "Son toplantılar")
                    Button("Tümü") { viewModel.show(.history) }
                        .buttonStyle(.qLink)
                }
                .padding(.horizontal, QTokens.Space.xs)
                VStack(spacing: 0) {
                    ForEach(store.sessions.prefix(3)) { session in
                        SessionListRow(session: session) { viewModel.show(.session(session.id)) }
                    }
                }
                .padding(.horizontal, -QTokens.Space.l)
            }
        }
    }
}
