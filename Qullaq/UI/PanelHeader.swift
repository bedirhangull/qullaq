//
//  PanelHeader.swift
//  Qullaq
//
//  The open panel's 32 pt top row (design/QullaqPanel.dc.html): a 150 pt zone left of the
//  camera with the screen's title, status or back link, and a 150 pt zone right of it with
//  icon buttons. Nothing sits over the camera in between.
//

import SwiftUI

struct PanelHeader: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder

    var body: some View {
        HStack(spacing: 0) {
            leading
                .frame(width: QTokens.Size.headerColumn, alignment: .leading)
            Spacer(minLength: 0)
            trailing
                .frame(width: QTokens.Size.headerColumn, alignment: .trailing)
        }
        .padding(.leading, leadingInset)
        .padding(.trailing, QTokens.Panel.headerTrailing)
    }

    private var leadingInset: CGFloat {
        switch viewModel.content {
        case .session, .settings, .setup: return QTokens.Panel.headerLeadingBack
        default: return QTokens.Panel.headerLeading
        }
    }

    // MARK: Leading

    @ViewBuilder
    private var leading: some View {
        switch viewModel.content {
        case .greeting, .autoStart:
            EmptyView()
        case .live:
            activity(live: true)
        case .processing:
            activity(live: false)
        case .session:
            back("Geçmiş", to: .history)
        case .settings, .setup:
            back("Ana sayfa", to: .home)
        case .home, .history:
            if recorder.isBusy {
                // Recording or processing elsewhere: the title becomes the way back to it.
                Button { viewModel.show(recorder.preferredContent) } label: { activity(live: recorder.isRecording) }
                    .buttonStyle(.plain)
                    .help(recorder.isRecording ? "Canlı transkripte dön" : "İşlemeye dön")
            } else {
                title(viewModel.content == .history ? "Geçmiş" : "Qullaq")
            }
        }
    }

    private func title(_ text: String) -> some View {
        HStack(spacing: QTokens.Space.m) {
            QPixelLogo(size: QTokens.Size.logoNotch)
            Text(text)
                .qText(QTokens.Typography.calloutStrong)
                .foregroundStyle(QTokens.Text.primary)
        }
    }

    /// "Kayıtta" with the spreading ring, or "İşleniyor" with the spinner, in the light violet.
    private func activity(live: Bool) -> some View {
        HStack(spacing: QTokens.Space.m) {
            if live {
                QPulseDot(pulsesCore: false)
            } else {
                QSpinner(size: QTokens.Size.spinner)
            }
            Text(live ? liveLabel : "İşleniyor")
                .qText(QTokens.Typography.calloutStrong)
                .foregroundStyle(QTokens.Palette.speakerMe)
                .lineLimit(1)
        }
    }

    private var liveLabel: String {
        switch recorder.phase {
        case .preparing: return "Hazırlanıyor"
        case .recording: return recorder.currentSession?.mode == .room ? "Ortamı dinliyor" : "Kayıtta"
        default: return "Kayıtta"
        }
    }

    private func back(_ label: String, to content: NotchContent) -> some View {
        Button { viewModel.show(content) } label: {
            QIcon.chevronLeft.image(size: QTokens.Size.iconMedium)
            Text(label)
        }
        .buttonStyle(.qBack)
    }

    // MARK: Trailing

    @ViewBuilder
    private var trailing: some View {
        switch viewModel.content {
        case .greeting, .autoStart:
            EmptyView()
        case .home, .history, .session, .settings, .setup:
            // The same three buttons on every browsing screen, so nothing jumps or disappears
            // while moving between them; the current screen's button is marked and leads home.
            HStack(spacing: QTokens.Size.headerIconGap) {
                navButton(.clock, help: "Geçmiş", screen: .history)
                navButton(.sliders, help: "Ayarlar", screen: .settings)
                collapseButton
            }
        case .live, .processing:
            collapseButton
        }
    }

    private func navButton(_ icon: QIcon, help: String, screen: NotchContent) -> some View {
        let active = viewModel.content == screen
        return Button { viewModel.show(active ? .home : screen) } label: { icon.image(size: QTokens.Size.iconLarge) }
            .buttonStyle(QIconButtonStyle(active: active))
            .help(active ? "Ana sayfa" : help)
            .accessibilityLabel(help)
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var collapseButton: some View {
        iconButton(.chevronUp, help: "Küçült") { viewModel.close() }
    }

    private func iconButton(_ icon: QIcon, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { icon.image(size: QTokens.Size.iconLarge) }
            .buttonStyle(.qIcon)
            .help(help)
            .accessibilityLabel(help)
    }
}
