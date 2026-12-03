//
//  SetupView.swift
//  Qullaq
//
//  "Kurulum": everything Qullaq needs, one card, one row per service in the settings screen's
//  language (design/QullaqPanel.dc.html, "Ayarlar"): monogram tile, name, what it does, and on
//  the right a green badge when ready or the one action that gets it there.
//

import SwiftUI

struct SetupView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var claude = AppEnvironment.shared.claude
    @ObservedObject private var whisper = AppEnvironment.shared.whisper
    @ObservedObject private var calendar = AppEnvironment.shared.calendar
    @ObservedObject private var linear = AppEnvironment.shared.linear
    @ObservedObject private var notion = AppEnvironment.shared.notion
    @ObservedObject private var settings = AppSettings.shared

    private var steps: [SetupStep] {
        SetupChecklist.steps(.init(
            claude: claude.status,
            whisper: whisper.state,
            calendarAuthorized: calendar.isAuthorized,
            linearConnected: linear.isConnected,
            notionConfigured: notion.isConfigured
        ))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.l) {
            VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Kurulum")
                        .qText(QTokens.Typography.title)
                        .foregroundStyle(QTokens.Text.primary)
                    Spacer(minLength: QTokens.Space.m)
                    Text(SetupChecklist.summary(steps))
                        .qText(QTokens.Typography.mono)
                        .foregroundStyle(QTokens.Text.timestamp)
                }
                Text("Birkaç adımda toplantılarını dinleyip taskları çıkarmaya hazır olurum.")
                    .qText(QTokens.Typography.callout)
                    .foregroundStyle(QTokens.Text.muted)
            }

            VStack(spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    if index > 0 { QRowSeparator() }
                    SetupStepRow(step: step) { perform(step) }
                }
            }
            .background(QCardBackground())

            Spacer(minLength: 0)
        }
        .task {
            if case .unknown = claude.status { await claude.refreshStatus() }
        }
    }

    private func perform(_ step: SetupStep) {
        switch step.id {
        case .claude:
            switch claude.status {
            case .notLoggedIn where settings.claudeMode == .claudeCode:
                claude.openLoginInTerminal()
            case .failed:
                Task { await claude.refreshStatus() }
            default:
                viewModel.show(.settings)
            }
        case .whisper:
            whisper.prepareInBackground()
        case .calendar:
            Task { await calendar.requestAccess() }
        case .linear, .notion:
            viewModel.show(.settings)
        }
    }
}

private struct SetupStepRow: View {
    let step: SetupStep
    let action: () -> Void

    var body: some View {
        HStack(spacing: QTokens.Space.l) {
            Text(step.letter)
                .qText(QTokens.Typography.monogram)
                .foregroundStyle(QTokens.Fill.monogramText)
                .frame(width: QTokens.Size.monogram, height: QTokens.Size.monogram)
                .background(RoundedRectangle(cornerRadius: QTokens.Radius.m, style: .continuous).fill(QTokens.Fill.monogram))
            VStack(alignment: .leading, spacing: 1) {
                Text(step.title)
                    .qText(QTokens.Typography.bodyStrong)
                    .foregroundStyle(QTokens.Text.primary)
                Text(subtitle)
                    .qText(QTokens.Typography.caption)
                    .foregroundStyle(isFailed ? QTokens.Palette.error : QTokens.Text.meta)
                    .lineLimit(1)
            }
            Spacer(minLength: QTokens.Space.m)
            trailing
        }
        .padding(.vertical, QTokens.Space.l)
        .padding(.horizontal, QTokens.Space.lx)
        .accessibilityElement(children: .combine)
    }

    private var isFailed: Bool {
        if case .failed = step.state { return true }
        return false
    }

    private var subtitle: String {
        if case .failed(let message, _) = step.state { return message }
        return step.detail
    }

    @ViewBuilder
    private var trailing: some View {
        switch step.state {
        case .done(let label):
            QStatusBadge(kind: .connected, text: label)
        case .working(let label):
            HStack(spacing: QTokens.Space.s) {
                QSpinner(size: QTokens.Size.spinnerSmall)
                Text(label)
                    .qText(QTokens.Typography.captionMedium)
                    .monospacedDigit()
                    .foregroundStyle(QTokens.Text.muted)
            }
        case .pending(let title), .failed(_, let title):
            Button(title, action: action)
                .buttonStyle(.qSecondarySmall)
        }
    }
}
