//
//  NotchRootView.swift
//  Qullaq
//
//  The notch itself: a black silhouette that blends into the hardware notch when idle,
//  grows small status "ears" while listening or thinking, and opens into the panel.
//  Layout approach adapted from Claude Island (Apache-2.0); see NOTICE.
//

import SwiftUI

private let cornerRadii = (
    opened: (top: CGFloat(19), bottom: CGFloat(24)),
    closed: (top: CGFloat(6), bottom: CGFloat(14))
)

/// What the closed notch shows on its sides.
enum ClosedActivity: Equatable {
    case none
    case prompt
    case preparing
    case recording
    case working
    case done
    case failed
}

struct NotchRootView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var watcher = AppEnvironment.shared.meetingWatcher

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false
    @State private var bounce = false

    // MARK: Derived state

    private var activity: ClosedActivity {
        switch recorder.phase {
        case .preparing: return .preparing
        case .recording: return .recording
        case .finishing, .analyzing: return .working
        case .failed: return .failed
        case .idle:
            if watcher.prompt != nil { return .prompt }
            if recorder.unseenSessionID != nil { return .done }
            return .none
        }
    }

    private var closedNotchSize: CGSize { viewModel.deviceNotchRect.size }

    private var sideWidth: CGFloat { max(0, closedNotchSize.height - 12) + 14 }

    private var expansionWidth: CGFloat {
        activity == .none ? 0 : 2 * sideWidth + (activity == .recording ? 34 : 0)
    }

    private var isOpened: Bool { viewModel.status == .opened }

    private var panelSize: CGSize { isOpened ? viewModel.openedSize : closedNotchSize }

    private var shape: NotchShape {
        NotchShape(
            topCornerRadius: isOpened ? cornerRadii.opened.top : cornerRadii.closed.top,
            bottomCornerRadius: isOpened ? cornerRadii.opened.bottom : cornerRadii.closed.bottom
        )
    }

    // MARK: Body

    var body: some View {
        VStack(spacing: 0) {
            notchLayout
                .frame(maxWidth: isOpened ? panelSize.width : nil, alignment: .top)
                .padding(.horizontal, isOpened ? cornerRadii.opened.top : cornerRadii.closed.bottom)
                .padding([.horizontal, .bottom], isOpened ? 12 : 0)
                // Pure black like the hardware; a soft black shadow separates it from bright windows.
                .background(Color.black)
                .clipShape(shape)
                .shadow(color: .black.opacity(isOpened ? 0.5 : 0), radius: 16, y: 6)
                .frame(maxWidth: isOpened ? panelSize.width : nil, maxHeight: isOpened ? panelSize.height : nil, alignment: .top)
                .scaleEffect(bounce ? 1.02 : 1, anchor: .top)
                .animation(panelAnimation, value: viewModel.status)
                .animation(reduceMotion ? Q.enter : Q.open, value: viewModel.content)
                .animation(Q.enter, value: activity)
                .animation(.spring(response: 0.24, dampingFraction: 0.7), value: bounce)
        }
        .opacity(isVisible ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .onAppear {
            viewModel.closedExpansion = expansionWidth
            updateVisibility()
        }
        .onChange(of: activity) { _, _ in
            viewModel.closedExpansion = expansionWidth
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
    }

    /// Opening grows out of the notch with a short spring; closing settles without overshoot.
    /// With Reduce Motion the size change is a plain ease-out.
    private var panelAnimation: Animation {
        if reduceMotion { return Q.enter }
        return isOpened ? Q.open : Q.close
    }

    /// Opening: content materializes slightly below full size. Closing: it just fades, quickly.
    private var openTransition: AnyTransition {
        let insertion: AnyTransition = reduceMotion ? .opacity : .scale(scale: 0.96, anchor: .top).combined(with: .opacity)
        return .asymmetric(insertion: insertion.animation(Q.enter), removal: .opacity.animation(Q.exit))
    }

    /// Switching screens inside the open panel: a short cross-fade while the panel resizes.
    private var swapTransition: AnyTransition {
        .asymmetric(insertion: .opacity.animation(Q.enter.delay(0.04)), removal: .opacity.animation(Q.exit))
    }

    private func updateVisibility() {
        // Without a hardware notch the closed state is invisible: the menu bar ear stands in.
        let closedVisible = viewModel.hasPhysicalNotch && activity != .none
        if isOpened || closedVisible {
            isVisible = true
        } else {
            // Let the close animation finish before blending back into the hardware notch.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if viewModel.status == .closed && !(viewModel.hasPhysicalNotch && activity != .none) {
                    isVisible = false
                }
            }
        }
    }

    // MARK: Layout

    @ViewBuilder
    private var notchLayout: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
                .frame(height: max(24, closedNotchSize.height))

            if isOpened {
                ZStack(alignment: .top) {
                    contentView
                        .id(viewModel.content)
                        .transition(swapTransition)
                }
                // 2 × (corner inset 19 + padding 12) = 62; header + top/bottom padding = 20.
                .frame(width: panelSize.width - 62, height: panelSize.height - max(24, closedNotchSize.height) - 20, alignment: .top)
                .padding(.top, 8)
                .transition(openTransition)
            }
        }
    }

    @ViewBuilder
    private var headerRow: some View {
        if isOpened {
            OpenedHeader(viewModel: viewModel)
                .frame(height: closedNotchSize.height)
        } else {
            HStack(spacing: 0) {
                if activity != .none {
                    leftEar.frame(width: sideWidth + (activity == .recording ? 34 : 0) / 2, alignment: .center)
                }
                Rectangle()
                    .fill(activity == .none ? .clear : .black)
                    .frame(width: closedNotchSize.width - (activity == .none ? 20 : cornerRadii.closed.top))
                if activity != .none {
                    rightEar.frame(width: sideWidth + (activity == .recording ? 34 : 0) / 2, alignment: .center)
                }
            }
            .frame(height: closedNotchSize.height)
        }
    }

    @ViewBuilder
    private var leftEar: some View {
        switch activity {
        case .recording:
            HStack(spacing: 5) {
                RecordingDot(size: 7)
                WaveformBars(level: max(recorder.transcriber?.levels[.me] ?? 0, recorder.transcriber?.levels[.them] ?? 0), bars: 4, height: 11)
            }
        case .prompt:
            Circle()
                .fill(Q.accent)
                .frame(width: 5, height: 5)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Q.warning)
        default:
            EarGlyph(size: 12)
        }
    }

    @ViewBuilder
    private var rightEar: some View {
        switch activity {
        case .recording:
            // The ear sits right of the camera: "I'm listening".
            HStack(spacing: 5) {
                EarGlyph(size: 11, animating: true)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(Fmt.clock(Date().timeIntervalSince(recorder.transcriber?.startedAt ?? Date())))
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(Q.textSecondary)
                }
            }
        case .preparing, .working:
            Spinner(size: 11)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Q.success)
        case .prompt:
            EarGlyph(size: 12, animating: true)
        case .failed, .none:
            EmptyView()
        }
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

// MARK: - Opened header

private struct OpenedHeader: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder

    var body: some View {
        HStack(spacing: 8) {
            QullaqWordmark(size: 12)
                .padding(.leading, 6)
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
        .padding(.trailing, 4)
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
