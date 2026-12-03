//
//  NotchRootView.swift
//  Qullaq
//
//  The notch itself: a black silhouette that blends into the hardware notch when idle,
//  grows purple "ears" while listening or thinking, and opens into the panel.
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
                .background {
                    ZStack {
                        Color.black
                        if isOpened {
                            Q.panelBackground
                            RadialGradient(
                                colors: [Q.purple.opacity(0.28), .clear],
                                center: .top, startRadius: 4, endRadius: panelSize.width * 0.55
                            )
                        }
                    }
                }
                .clipShape(shape)
                .overlay {
                    if isOpened {
                        shape.stroke(
                            LinearGradient(colors: [.clear, Q.purple.opacity(0.55)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1
                        )
                    }
                }
                .shadow(color: isOpened ? Q.purple.opacity(0.45) : (activity == .recording ? Q.purple.opacity(0.35) : .clear), radius: isOpened ? 18 : 8)
                .frame(maxWidth: isOpened ? panelSize.width : nil, maxHeight: isOpened ? panelSize.height : nil, alignment: .top)
                .scaleEffect(bounce ? 1.04 : 1, anchor: .top)
                .animation(isOpened ? Q.openSpring : Q.closeSpring, value: viewModel.status)
                .animation(Q.openSpring, value: viewModel.content)
                .animation(.smooth, value: activity)
                .animation(.spring(response: 0.25, dampingFraction: 0.45), value: bounce)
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
            bounce = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { bounce = false }
        }
    }

    private func updateVisibility() {
        if isOpened || activity != .none || !viewModel.hasPhysicalNotch {
            isVisible = true
        } else {
            // Let the close animation finish before blending back into the hardware notch.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if viewModel.status == .closed && activity == .none {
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
                contentView
                    // 2 × (corner inset 19 + padding 12) = 62; header + top/bottom padding = 20.
                    .frame(width: panelSize.width - 62, height: panelSize.height - max(24, closedNotchSize.height) - 20, alignment: .top)
                    .padding(.top, 8)
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.85, anchor: .top).combined(with: .opacity).animation(.smooth(duration: 0.32)),
                            removal: .opacity.animation(.easeOut(duration: 0.12))
                        )
                    )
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
                PulsingDot(size: 7)
                EarGlyph(size: 11, animating: true)
            }
        case .prompt:
            EarGlyph(size: 12, animating: true)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Q.warning)
        default:
            EarGlyph(size: 12)
        }
    }

    @ViewBuilder
    private var rightEar: some View {
        switch activity {
        case .recording:
            HStack(spacing: 5) {
                WaveformBars(level: max(recorder.transcriber?.levels[.me] ?? 0, recorder.transcriber?.levels[.them] ?? 0), bars: 4, height: 12)
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(Fmt.clock(Date().timeIntervalSince(recorder.transcriber?.startedAt ?? Date())))
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(Q.purpleHot)
                }
            }
        case .preparing, .working:
            PurpleSpinner(size: 12)
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Q.purpleHot)
                .shadow(color: Q.purple, radius: 4)
        case .prompt:
            Text("?")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Q.purpleHot)
        case .failed:
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(Q.warning)
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder
    private var contentView: some View {
        switch viewModel.content {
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
            QullaqWordmark(size: 13)
                .padding(.leading, 6)
            statusChip
            Spacer()
            if recorder.isRecording, viewModel.content != .live {
                Button {
                    viewModel.show(.live)
                } label: {
                    HStack(spacing: 5) {
                        PulsingDot(size: 6)
                        Text("Dinliyor")
                    }
                }
                .buttonStyle(GhostButtonStyle(compact: true, tint: Q.purpleHot))
            }
            IconButton(systemName: "house.fill", active: viewModel.content == .home, help: "Ana sayfa") {
                viewModel.show(recorder.isBusy ? recorder.preferredContent : .home)
            }
            IconButton(systemName: "clock.arrow.circlepath", active: viewModel.content == .history, help: "Geçmiş") {
                viewModel.show(.history)
            }
            IconButton(systemName: "gearshape.fill", active: viewModel.content == .settings, help: "Ayarlar") {
                viewModel.show(viewModel.content == .settings ? .home : .settings)
            }
        }
        .padding(.trailing, 4)
    }

    @ViewBuilder
    private var statusChip: some View {
        switch recorder.phase {
        case .recording: Chip(text: "KAYIT", filled: true)
        case .preparing: Chip(text: "HAZIRLANIYOR")
        case .finishing, .analyzing: Chip(text: "DÜŞÜNÜYOR")
        case .failed: Chip(text: "HATA", color: Q.warning)
        case .idle: EmptyView()
        }
    }
}
