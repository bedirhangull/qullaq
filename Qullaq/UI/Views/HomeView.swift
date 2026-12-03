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

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if case .failed(let message) = recorder.phase {
                failureBanner(message)
            }
            if let prompt = watcher.prompt {
                promptCard(prompt)
            } else {
                meetingCard
            }
            listenButtons
            if !setupItems.isEmpty {
                setupChecklist
            } else {
                recentSessions
            }
            Spacer(minLength: 0)
        }
        .qullaqScroll()
    }

    // MARK: Prompt

    private func promptCard(_ prompt: MeetingPrompt) -> some View {
        Card(highlighted: true) {
            HStack(alignment: .center, spacing: 12) {
                EarGlyph(size: 22, animating: true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(prompt.headline)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Q.text)
                        .lineLimit(2)
                    Text(prompt.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(Q.textDim)
                }
                Spacer()
                Button("Dinle") { watcher.accept() }
                    .buttonStyle(PurpleButtonStyle(compact: true))
                Button {
                    watcher.dismiss()
                    viewModel.close()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(GhostButtonStyle(compact: true))
                .help("Şimdi değil")
            }
        }
    }

    // MARK: Calendar

    @ViewBuilder
    private var meetingCard: some View {
        if let event = calendar.currentOrNextEvent {
            Card(highlighted: event.start <= Date()) {
                HStack(spacing: 12) {
                    VStack(spacing: 0) {
                        Text(Fmt.time.string(from: event.start))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(Q.purpleHot)
                        Text(event.start <= Date() ? "şimdi" : Fmt.relative(event.start))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Q.textFaint)
                    }
                    .frame(width: 56)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(event.title)
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                            .foregroundStyle(Q.text)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            if !event.attendeeSummary.isEmpty {
                                Label(event.attendeeSummary, systemImage: "person.2.fill")
                            }
                            if event.meetingURL != nil {
                                Label("Online", systemImage: "video.fill")
                            }
                        }
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Q.textDim)
                        .labelStyle(.titleAndIcon)
                    }
                    Spacer()
                    if let link = event.meetingURL, let url = URL(string: link) {
                        Button("Katıl") { NSWorkspace.shared.open(url) }
                            .buttonStyle(GhostButtonStyle(compact: true))
                    }
                }
            }
        } else if !calendar.isAuthorized {
            Card {
                HStack {
                    Image(systemName: "calendar.badge.plus")
                        .foregroundStyle(Q.purpleHot)
                    Text("Takvimini bağla, toplantıları tanıyayım.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Q.textDim)
                    Spacer()
                    Button("İzin ver") { Task { await calendar.requestAccess() } }
                        .buttonStyle(GhostButtonStyle(compact: true, tint: Q.purpleHot))
                }
            }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "calendar")
                    .foregroundStyle(Q.purpleHot)
                Text(nextEventLine)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Q.textDim)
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
        HStack(spacing: 10) {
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
                subtitle: "Yüz yüze · sadece mikrofon",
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
        let systemImage: String
    }

    private var setupItems: [SetupItem] {
        var items: [SetupItem] = []
        if case .ready = claude.status {} else {
            items.append(SetupItem(id: "claude", title: "Claude'a giriş yap", systemImage: "sparkles"))
        }
        if !linear.isConnected {
            items.append(SetupItem(id: "linear", title: "Linear'ı bağla", systemImage: "link"))
        }
        switch whisper.state {
        case .notInstalled, .failed:
            items.append(SetupItem(id: "whisper", title: "Whisper modelini indir", systemImage: "arrow.down.circle"))
        default:
            break
        }
        return items
    }

    private var setupChecklist: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: "Kurulum", trailing: "\(3 - setupItems.count)/3 hazır")
            ForEach(setupItems) { item in
                Button {
                    viewModel.show(.settings)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.systemImage)
                            .foregroundStyle(Q.purpleHot)
                            .frame(width: 18)
                        Text(item.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Q.text)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Q.textFaint)
                    }
                    .padding(.vertical, 7)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Q.card))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Recent

    @ViewBuilder
    private var recentSessions: some View {
        if !store.sessions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionTitle(text: "Son toplantılar", trailing: "\(store.sessions.count)")
                ForEach(store.sessions.prefix(3)) { session in
                    SessionRow(session: session) { viewModel.show(.session(session.id)) }
                }
            }
        }
    }

    private func failureBanner(_ message: String) -> some View {
        Card {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Q.warning)
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Q.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button {
                    recorder.dismissFailure()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(GhostButtonStyle(compact: true))
            }
        }
    }
}

private struct ListenTile: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let primary: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(primary ? AnyShapeStyle(.white) : AnyShapeStyle(Q.gradient))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(primary ? .white.opacity(0.8) : Q.textDim)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(primary ? AnyShapeStyle(Q.gradient) : AnyShapeStyle(Q.card))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(primary ? .white.opacity(0.2) : Q.purple.opacity(hovering ? 0.7 : 0.35), lineWidth: 1)
            )
            .shadow(color: primary ? Q.purple.opacity(hovering ? 0.9 : 0.6) : .clear, radius: hovering ? 16 : 10)
            .scaleEffect(hovering ? 1.015 : 1)
            .animation(Q.quick, value: hovering)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct SessionRow: View {
    let session: MeetingSession
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: session.mode == .room ? "ear.and.waveform" : "waveform.and.person.filled")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Q.purpleHot)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Q.text)
                        .lineLimit(1)
                    Text("\(Fmt.dayTime.string(from: session.startedAt)) · \(Fmt.duration(session.duration))")
                        .font(.system(size: 10))
                        .foregroundStyle(Q.textFaint)
                }
                Spacer()
                statusBadge
            }
            .padding(.vertical, 7)
            .padding(.horizontal, 10)
            .background(RoundedRectangle(cornerRadius: 10).fill(hovering ? Q.cardHover : Q.card))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch session.status {
        case .done:
            if let count = session.analysis?.taskContexts.count, count > 0 {
                Chip(text: "\(count) görev")
            } else {
                Chip(text: "not", color: Q.lilac)
            }
        case .failed: Chip(text: "hata", color: Q.warning)
        case .recording: Chip(text: "kayıt", filled: true)
        case .transcribing, .analyzing: Chip(text: "işleniyor")
        }
    }
}
