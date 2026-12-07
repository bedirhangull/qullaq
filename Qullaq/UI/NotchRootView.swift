//
//  NotchRootView.swift
//  Qullaq
//
//  The notch itself: a black silhouette that blends into the hardware notch when idle,
//  opens wings for detected / recording / processing / done / failed, and morphs into the
//  panel. Layout approach adapted from Claude Island (Apache-2.0); see NOTICE.
//

import SwiftUI

struct NotchRootView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var watcher = AppEnvironment.shared.meetingWatcher
    #if DEBUG
    @ObservedObject private var debug = ClosedNotchDebug.shared
    #endif

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false
    @State private var bounce = false
    /// The unseen session whose "done" moment has passed: the notch goes idle again.
    @State private var settledDoneID: UUID?

    // MARK: Derived state

    private var closedState: ClosedNotchState {
        #if DEBUG
        if let forced = debug.forced { return forced }
        #endif
        return ClosedNotchState.resolve(phase: recorder.phase, hasPrompt: watcher.prompt != nil, done: doneSummary)
    }

    private var doneSummary: ClosedNotchState.DoneSummary? {
        guard let id = recorder.unseenSessionID, id != settledDoneID else { return nil }
        let tasks = AppEnvironment.shared.store.session(id)?.analysis?.tasks ?? []
        return .init(taskCount: tasks.count, sentToNotion: !tasks.isEmpty && tasks.allSatisfy { $0.notionPageID != nil })
    }

    /// Runs the done → idle timer only while the done state is actually on screen.
    private var doneTimerID: UUID? {
        guard !isOpened, case .done = closedState else { return nil }
        return recorder.unseenSessionID
    }

    private var hardwareSize: CGSize { viewModel.deviceNotchRect.size }

    private var isOpened: Bool { viewModel.status == .opened }

    /// The body of the shape (without the ears).
    private var bodySize: CGSize {
        if isOpened { return viewModel.openedSize }
        return CGSize(width: hardwareSize.width + 2 * closedState.wing, height: hardwareSize.height)
    }

    private var shape: QNotchShape {
        QNotchShape(bottomRadius: isOpened ? QTokens.Radius.xl : QTokens.Radius.notchClosed)
    }

    private var closedVisible: Bool { viewModel.hasPhysicalNotch && closedState.kind != .idle }

    // MARK: Body

    var body: some View {
        ZStack(alignment: .top) {
            if isOpened {
                openedLayout
                    .transition(contentTransition(delay: QTokens.Motion.contentDelay))
            } else if closedState.kind != .idle {
                ClosedNotchView(
                    state: closedState,
                    hardwareWidth: hardwareSize.width,
                    height: hardwareSize.height,
                    recordingStart: recordingStart,
                    level: currentLevel
                )
                .id(closedState.kind)
                .transition(contentTransition(delay: QTokens.Motion.closedContentDelay))
            }
        }
        .frame(width: bodySize.width, height: bodySize.height, alignment: .top)
        .padding(.horizontal, QTokens.Radius.ear)
        .clipShape(shape)
        .background { background }
        .contentShape(shape)
        .scaleEffect(bounce ? 1.02 : 1, anchor: .top)
        .animation(morphAnimation, value: viewModel.status)
        .animation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.morph, value: viewModel.content)
        .animation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.morph, value: closedState.kind)
        .animation(.spring(response: 0.24, dampingFraction: 0.7), value: bounce)
        .opacity(isVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .onAppear {
            viewModel.closedExpansion = 2 * closedState.wing
            updateVisibility()
        }
        .onChange(of: closedState) { _, state in
            viewModel.closedExpansion = 2 * state.wing
            updateVisibility()
        }
        .onChange(of: viewModel.status) { _, status in
            if status == .opened, case .session(let id) = viewModel.content, recorder.unseenSessionID == id,
               viewModel.openReason != .notification {
                recorder.unseenSessionID = nil
            }
            updateVisibility()
        }
        .onChange(of: viewModel.content) { _, content in
            if case .session(let id) = content, recorder.unseenSessionID == id, viewModel.openReason != .notification {
                recorder.unseenSessionID = nil
            }
        }
        .onChange(of: viewModel.bounceToken) { _, _ in
            guard !reduceMotion else { return }
            bounce = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { bounce = false }
        }
        .task(id: doneTimerID) {
            guard let id = doneTimerID else { return }
            try? await Task.sleep(for: .seconds(QTokens.Motion.doneHold))
            guard !Task.isCancelled else { return }
            settledDoneID = id
        }
    }

    // MARK: Background

    /// Black like the hardware. Open: the violet floor light, hairline edges and a deep shadow.
    /// Closed: recording glows violet, done glows green, everything else casts nothing.
    private var background: some View {
        ZStack {
            closedGlow
            shape.fill(Color.black)
                .shadow(color: isOpened ? QTokens.Gradient.panelShadow : .clear,
                        radius: QTokens.Panel.shadowRadius, y: QTokens.Panel.shadowY)
            ZStack(alignment: .bottom) {
                QPanelGlow()
                UnevenRoundedRectangle(bottomLeadingRadius: QTokens.Radius.xl, bottomTrailingRadius: QTokens.Radius.xl, style: .circular)
                    .strokeBorder(QTokens.Gradient.panelSideLine, lineWidth: QTokens.Stroke.hairline)
                QTokens.Gradient.panelBottomLine
                    .frame(height: QTokens.Stroke.hairline)
                    .padding(.horizontal, QTokens.Radius.xl)
            }
            .padding(.horizontal, QTokens.Radius.ear)
            .clipShape(shape)
            .opacity(isOpened ? 1 : 0)
        }
        .allowsHitTesting(false)
    }

    /// The spec's closed glow as CSS draws it (`0 6px 24px -4px`): the body shrunk by the
    /// negative spread, dropped and blurred. A plain `.shadow` has no spread and came out wider
    /// and stronger than the design.
    private var closedGlow: some View {
        let inset = -QTokens.Panel.closedShadowSpread
        let radius = max(0, QTokens.Radius.notchClosed - inset)
        return UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .circular)
            .fill(closedGlowColor)
            .padding(.horizontal, QTokens.Radius.ear + inset)
            .padding(.vertical, inset)
            .offset(y: QTokens.Panel.closedShadowY)
            .blur(radius: QTokens.Panel.closedShadowRadius)
            .opacity(isOpened ? 0 : 1)
    }

    private var closedGlowColor: Color {
        switch closedState.kind {
        case .recording: return QTokens.Gradient.recordingShadow
        case .done: return QTokens.Gradient.doneShadow
        default: return .clear
        }
    }

    // MARK: Motion

    /// Width, height and corners in one interruptible spring. Closing waits for the content to
    /// fade first. Reduce Motion: a short ease.
    private var morphAnimation: Animation {
        if reduceMotion { return QTokens.Motion.reduced }
        return isOpened ? QTokens.Motion.morph : QTokens.Motion.morph.delay(QTokens.Motion.contentOutDuration)
    }

    /// Content materializes (blur 8 → 0, scale .97 → 1, 4 pt drop, fade in) after the shape
    /// starts moving, and leaves with a quick fade. Reduce Motion: fades only.
    private func contentTransition(delay: Double) -> AnyTransition {
        let insertion: AnyTransition = reduceMotion
            ? .opacity.animation(QTokens.Motion.reduced)
            : .modifier(active: Materialize(progress: 0), identity: Materialize(progress: 1))
                .animation(QTokens.Motion.materialize.delay(delay))
        let removal: AnyTransition = .opacity.animation(reduceMotion ? QTokens.Motion.reduced : QTokens.Motion.contentOut)
        return .asymmetric(insertion: insertion, removal: removal)
    }

    /// Switching screens inside the open panel: a short cross-fade while the panel resizes.
    private var swapTransition: AnyTransition {
        .asymmetric(insertion: .opacity.animation(Q.enter.delay(0.04)), removal: .opacity.animation(Q.exit))
    }

    private func updateVisibility() {
        // Without a hardware notch the closed state is invisible: the menu bar ear stands in.
        if isOpened || closedVisible {
            isVisible = true
        } else {
            // Let the content fade and the shape fold before blending back into the hardware.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                if viewModel.status == .closed && !closedVisible {
                    isVisible = false
                }
            }
        }
    }

    // MARK: Recording inputs

    private var recordingStart: Date {
        if let start = recorder.transcriber?.startedAt { return start }
        #if DEBUG
        if debug.forced != nil { return debug.start }
        #endif
        return Date()
    }

    private func currentLevel() -> Float {
        #if DEBUG
        if debug.forced != nil { return debug.level() }
        #endif
        let levels = recorder.transcriber?.levels ?? [:]
        return max(levels[.me] ?? 0, levels[.them] ?? 0)
    }

    // MARK: Opened layout

    private var openedLayout: some View {
        let size = viewModel.openedSize
        let inset = QTokens.Panel.contentInset
        return VStack(alignment: .leading, spacing: 0) {
            OpenedHeader(viewModel: viewModel)
                .frame(height: hardwareSize.height)

            ZStack(alignment: .top) {
                contentView
                    .id(viewModel.content)
                    .transition(swapTransition)
            }
            .frame(width: size.width - 2 * inset, height: size.height - hardwareSize.height - QTokens.Space.m - QTokens.Space.l, alignment: .top)
            .padding(.top, QTokens.Space.m)
        }
        .padding(.horizontal, inset)
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    @ViewBuilder
    private var contentView: some View {
        switch viewModel.content {
        case .greeting: GreetingView(viewModel: viewModel)
        case .home: HomeView(viewModel: viewModel)
        case .live: LiveView(viewModel: viewModel)
        case .processing: ProcessingView(viewModel: viewModel)
        case .session(let id): SessionDetailView(viewModel: viewModel, sessionID: id)
        case .history: HistoryView(viewModel: viewModel)
        case .settings: SettingsView(viewModel: viewModel)
        }
    }
}

/// The spec's qIn keyframe as a transition: blur 8 → 0, scale .97 → 1, y −4 → 0, opacity 0 → 1.
private struct Materialize: ViewModifier {
    let progress: CGFloat

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: (1 - progress) * QTokens.Motion.contentBlur)
            .scaleEffect(1 - (1 - progress) * (1 - QTokens.Motion.contentScale), anchor: .top)
            .offset(y: (1 - progress) * QTokens.Motion.contentOffset)
    }
}

// MARK: - Opened header

private struct OpenedHeader: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder

    var body: some View {
        HStack(spacing: 8) {
            QPixelLogo(size: QTokens.Size.logoNotch)
            statusChip
                .transition(.opacity.animation(Q.enter))
            Spacer()
            IconButton(systemName: "house", active: viewModel.content == .home, help: "Ana sayfa") {
                viewModel.show(recorder.isBusy ? recorder.preferredContent : .home)
            }
            IconButton(systemName: "clock", active: viewModel.content == .history, help: "Geçmiş") {
                viewModel.show(.history)
            }
            IconButton(systemName: "gearshape", active: viewModel.content == .settings, help: "Ayarlar") {
                viewModel.show(viewModel.content == .settings ? .home : .settings)
            }
        }
    }

    @ViewBuilder
    private var statusChip: some View {
        switch recorder.phase {
        case .recording:
            // Doubles as the way back to the live screen.
            Button {
                viewModel.show(.live)
            } label: {
                HStack(spacing: 6) {
                    RecordingDot(size: 6)
                    Text("Dinliyor")
                }
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .help("Canlı transkripte git")
        case .preparing: Chip(text: "Hazırlanıyor")
        case .finishing, .analyzing: Chip(text: "Analiz ediliyor", dot: Q.accent)
        case .failed: Chip(text: "Hata", dot: Q.warning)
        case .idle: EmptyView()
        }
    }
}
