//
//  HomeView.swift
//  Qullaq
//
//  Meeting prompt, next meeting from the calendar, the two listen buttons
//  ("Toplantıyı dinle" / "Ortamı dinle"), setup checklist and recent sessions.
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
    @ObservedObject private var whisper = AppEnvironment.shared.whisper

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let failureMessage {
                failureBanner(failureMessage)
                    .transition(appear)
            }
            Group {
                if let prompt = watcher.prompt {
                    promptCard(prompt)
                } else {
                    meetingCard
                }
            }
            .transition(appear)
            listenButtons
            if pendingSetupCount > 0 {
                setupChecklist
            } else {
                recentSessions
            }
            Spacer(minLength: 0)
        }
        .animation(Q.enter, value: failureMessage)
        .animation(Q.enter, value: watcher.prompt != nil)
        .qullaqScroll()
    }

    /// Cards that appear in place: fade (plus a hair of scale from the top unless Reduce Motion).
    private var appear: AnyTransition {
        let insertion: AnyTransition = reduceMotion
            ? .opacity
            : .opacity.combined(with: .scale(scale: 0.98, anchor: .top))
        return .asymmetric(insertion: insertion, removal: .opacity.animation(Q.exit))
    }

    private var failureMessage: String? {
        if case .failed(let message) = recorder.phase { return message }
        return nil
    }

    // MARK: Prompt

    private func promptCard(_ prompt: MeetingPrompt) -> some View {
        Card(highlighted: true) {
            HStack(alignment: .center, spacing: 12) {
                QPixelLogo(size: QTokens.Size.logoNotch)
                VStack(alignment: .leading, spacing: 2) {
                    Text(prompt.headline)
                        .font(Q.Font.headline)
                        .foregroundStyle(Q.text)
                        .lineLimit(2)
                    Text(prompt.detail)
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Button("Şimdi değil") {
                    watcher.dismiss()
                    viewModel.close()
                }
                .buttonStyle(PlainTextButtonStyle())
                Button("Dinle") { watcher.accept() }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
            }
        }
    }

    // MARK: Calendar

    @ViewBuilder
    private var meetingCard: some View {
        if let event = calendar.currentOrNextEvent {
            let isLive = event.start <= Date()
            Card(highlighted: isLive) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Fmt.time.string(from: event.start))
                            .font(Q.Font.headline.monospacedDigit())
                            .foregroundStyle(Q.text)
                        Text(isLive ? "Şimdi" : Fmt.relative(event.start))
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.textTertiary)
                            .lineLimit(1)
                    }
                    .frame(width: 56, alignment: .leading)
                    Rectangle()
                        .fill(Q.hairline)
                        .frame(width: 1, height: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.title)
                            .font(Q.Font.headline)
                            .foregroundStyle(Q.text)
                            .lineLimit(1)
                        HStack(spacing: 10) {
                            if !event.attendeeSummary.isEmpty {
                                Label(event.attendeeSummary, systemImage: "person.2")
                            }
                            if event.meetingURL != nil {
                                Label("Online", systemImage: "video")
                            }
                        }
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textSecondary)
                        .labelStyle(.titleAndIcon)
                        .lineLimit(1)
                    }
                    Spacer(minLength: 8)
                    if let link = event.meetingURL, let url = URL(string: link) {
                        Button("Katıl") { NSWorkspace.shared.open(url) }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                    }
                }
            }
        } else if !calendar.isAuthorized {
            Card {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.system(size: 13))
                        .foregroundStyle(Q.textSecondary)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Takvimini bağla")
                            .font(Q.Font.callout)
                            .foregroundStyle(Q.text)
                        Text("Toplantılar başlarken haber vereyim.")
                            .font(Q.Font.caption)
                            .foregroundStyle(Q.textSecondary)
                    }
                    Spacer(minLength: 8)
                    Button("İzin ver") { Task { await calendar.requestAccess() } }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                }
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .font(.system(size: 11))
                    .foregroundStyle(Q.textTertiary)
                Text(nextEventLine)
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
    }

    private var nextEventLine: String {
        if let next = calendar.nextEvents.first {
            return "Sıradaki: \(next.title) · \(Fmt.dayTime.string(from: next.start))"
        }
        return "Bugün başka toplantı yok."
    }

    // MARK: Listen

    private var listenButtons: some View {
        HStack(spacing: 8) {
            ListenTile(
                title: "Toplantıyı dinle",
                subtitle: "Mikrofon + sistem sesi",
                systemImage: "waveform.and.person.filled",
                primary: true
            ) {
                recorder.start(mode: .meeting, event: watcher.prompt?.event ?? calendar.currentOrNextEvent)
            }
            ListenTile(
                title: "Ortamı dinle",
                subtitle: "Yüz yüze, yalnızca mikrofon",
                systemImage: "ear.and.waveform",
                primary: false
            ) {
                recorder.start(mode: .room, event: calendar.currentOrNextEvent)
            }
        }
    }

    // MARK: Setup

    private struct SetupItem: Identifiable {
        let id: String
        let title: String
        let done: Bool
    }

    private var setupItems: [SetupItem] {
        let claudeReady: Bool = {
            if case .ready = claude.status { return true }
            return false
        }()
        let whisperReady: Bool = {
            switch whisper.state {
            case .notInstalled, .failed: return false
            default: return true
            }
        }()
        return [
            SetupItem(id: "claude", title: claudeReady ? "Claude hazır" : "Claude'a giriş yap", done: claudeReady),
            SetupItem(id: "linear", title: linear.isConnected ? "Linear bağlı" : "Linear'ı bağla", done: linear.isConnected),
            SetupItem(id: "whisper", title: whisperReady ? "Whisper modeli hazır" : "Whisper modelini indir", done: whisperReady),
        ]
    }

    private var pendingSetupCount: Int { setupItems.filter { !$0.done }.count }

    private var setupChecklist: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(text: "Kurulum", trailing: "\(setupItems.count - pendingSetupCount)/\(setupItems.count) hazır")
            VStack(spacing: 0) {
                ForEach(Array(setupItems.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { rowDivider }
                    SetupRow(title: item.title, done: item.done) { viewModel.show(.settings) }
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: Q.radius, style: .continuous).fill(Q.surface))
        }
    }

    // MARK: Recent

    @ViewBuilder
    private var recentSessions: some View {
        if !store.sessions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(text: "Son toplantılar")
                    Button("Tümü") { viewModel.show(.history) }
                        .buttonStyle(PlainTextButtonStyle(tint: Q.accent))
                }
                VStack(spacing: 0) {
                    ForEach(Array(store.sessions.prefix(3).enumerated()), id: \.element.id) { index, session in
                        if index > 0 { rowDivider }
                        SessionRow(session: session) { viewModel.show(.session(session.id)) }
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: Q.radius, style: .continuous).fill(Q.surface))
            }
        }
    }

    /// Hairline between grouped rows, aligned with the row text (8 padding + 18 icon + 10 spacing).
    private var rowDivider: some View {
        Rectangle()
            .fill(Q.hairline)
            .frame(height: 1)
            .padding(.leading, 36)
            .padding(.trailing, 8)
    }

    private func failureBanner(_ message: String) -> some View {
        Card {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(Q.warning)
                Text(message)
                    .font(Q.Font.body)
                    .foregroundStyle(Q.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button("Kapat") { recorder.dismissFailure() }
                    .buttonStyle(PlainTextButtonStyle())
            }
        }
    }
}

// MARK: - Listen tile

private struct ListenTile: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let primary: Bool
    let action: () -> Void

    @State private var hovering = false

    private let shape = RoundedRectangle(cornerRadius: Q.radius, style: .continuous)

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 16))
                    .foregroundStyle(primary ? Q.text : Q.textSecondary)
                    .frame(height: 20, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Q.Font.headline)
                        .foregroundStyle(Q.text)
                    Text(subtitle)
                        .font(Q.Font.caption)
                        .foregroundStyle(Q.textSecondary)
                        .lineLimit(1)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(fill))
            .overlay {
                if primary {
                    shape.strokeBorder(Q.hairline, lineWidth: 1)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle(scale: 0.98))
        .animation(Q.hover, value: hovering)
        .onHover { hovering = $0 }
    }

    /// The meeting tile sits one step above the room tile; hover lifts each one more step.
    private var fill: Color {
        if primary { return hovering ? Q.surfacePressed : Q.surfaceHover }
        return hovering ? Q.surfaceHover : Q.surface
    }
}

// MARK: - Rows

private struct SetupRow: View {
    let title: String
    let done: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundStyle(done ? Q.success : Q.textTertiary)
                    .frame(width: 18)
                Text(title)
                    .font(Q.Font.body)
                    .foregroundStyle(done ? Q.textSecondary : Q.text)
                Spacer(minLength: 8)
                if !done {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Q.textTertiary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: Q.radiusSmall, style: .continuous)
                    .fill(hovering ? Q.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.99))
        .animation(Q.hover, value: hovering)
        .onHover { hovering = $0 }
        .accessibilityValue(done ? "Hazır" : "Bekliyor")
    }
}

/// One session in a list (home's recent sessions, history). Transparent until hovered, so it
/// works both inside a grouped surface and directly on the panel.
struct SessionRow: View {
    let session: MeetingSession
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: session.mode == .room ? "ear.and.waveform" : "waveform.and.person.filled")
                    .font(.system(size: 12))
                    .foregroundStyle(Q.textTertiary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title)
                        .font(Q.Font.callout)
                        .foregroundStyle(Q.text)
                        .lineLimit(1)
                    Text("\(Fmt.dayTime.string(from: session.startedAt)) · \(Fmt.duration(session.duration))")
                        .font(Q.Font.caption.monospacedDigit())
                        .foregroundStyle(Q.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                statusBadge
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Q.textTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: Q.radiusSmall, style: .continuous)
                    .fill(hovering ? Q.surfaceHover : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle(scale: 0.99))
        .animation(Q.hover, value: hovering)
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch session.status {
        case .done:
            if let count = session.analysis?.taskContexts.count, count > 0 {
                Chip(text: "\(count) görev")
            } else {
                Chip(text: "Not")
            }
        case .failed: Chip(text: "Hata", dot: Q.warning)
        case .recording: Chip(text: "Kayıt", dot: Q.recording)
        case .transcribing, .analyzing: Chip(text: "İşleniyor")
        }
    }
}
