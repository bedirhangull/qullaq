//
//  ProcessingView.swift
//  Qullaq
//
//  After "Bitir" (design/QullaqPanel.dc.html, "İşleniyor"): the meeting's title, a card with
//  the pipeline's three steps under a progress line, skeletons where the summary and tasks
//  will appear, and a note that the panel can be closed. Driven by MeetingRecorder.pipeline.
//

import SwiftUI

struct ProcessingView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder
    @ObservedObject private var notion = AppEnvironment.shared.notion

    private var pipeline: PipelineProgress {
        recorder.pipeline ?? PipelineProgress(startedAt: Date())
    }

    /// The recorder's live progress line ("Claude parça 1/3'ü okuyor…") for the running step.
    private var liveMessage: String? {
        switch recorder.phase {
        case .finishing(let text), .analyzing(let text): return text.isEmpty ? nil : text
        default: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            title
                .padding(.bottom, QTokens.Space.xl)
            steps
            skeletons
                .padding(.top, QTokens.Space.section)
            Spacer(minLength: QTokens.Space.l)
            Text("Paneli kapatabilirsin, bitince notch'tan haber veririm.")
                .qText(QTokens.Typography.callout)
                .foregroundStyle(QTokens.Text.section)
                .frame(maxWidth: .infinity)
                .padding(.bottom, QTokens.Space.m)
        }
        .onChange(of: recorder.phase) { _, phase in
            if phase == .idle, case .processing = viewModel.content {
                viewModel.show(recorder.preferredContent)
            }
        }
    }

    // MARK: Title

    private var title: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.xxs + 1) {
            Text(recorder.currentSession?.title ?? "Toplantı")
                .qText(QTokens.Typography.headline)
                .foregroundStyle(QTokens.Text.primary)
                .lineLimit(1)
            if let session = recorder.currentSession {
                Text(Self.meta(duration: session.duration, lines: session.segments.count))
                    .qText(QTokens.Typography.callout)
                    .monospacedDigit()
                    .foregroundStyle(QTokens.Text.meta)
            }
        }
    }

    /// "42 dk · 318 satır transkript"; just the length until the transcript is merged.
    static func meta(duration: TimeInterval, lines: Int) -> String {
        lines > 0 ? "\(Fmt.duration(duration)) · \(lines) satır transkript" : Fmt.duration(duration)
    }

    // MARK: Steps

    private var steps: some View {
        VStack(spacing: 0) {
            ForEach(PipelineProgress.Step.allCases, id: \.self) { step in
                if step != .transcript { QRowSeparator() }
                PipelineStepRow(
                    title: Self.title(of: step),
                    subtitle: pipeline.state(of: step) == .running ? runningSubtitle(of: step) : nil,
                    detail: pipeline.detail(of: step),
                    state: pipeline.state(of: step)
                )
            }
        }
        .background(QCardBackground())
        .overlay(alignment: .top) {
            QProgressLine(fraction: pipeline.fraction)
        }
        .clipShape(RoundedRectangle(cornerRadius: QTokens.Radius.l, style: .continuous))
        .animation(QTokens.Motion.fade, value: pipeline)
    }

    /// The Notion step names the database; the others show the recorder's live progress line.
    private func runningSubtitle(of step: PipelineProgress.Step) -> String {
        if step == .notion { return Self.notionSubtitle(databaseTitle: notion.databaseTitle) }
        return liveMessage ?? Self.subtitle(of: step)
    }

    /// "Sprint Görevleri · yazılıyor". The name stays as typed: the Turkish case ending ("'ne",
    /// "'e", "'ya") cannot be told from the name alone.
    static func notionSubtitle(databaseTitle: String?) -> String {
        guard let name = databaseTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return subtitle(of: .notion)
        }
        return "\(name) · yazılıyor"
    }

    static func title(of step: PipelineProgress.Step) -> String {
        switch step {
        case .transcript: return "Metin düzeltiliyor"
        case .tasks: return "Tasklar çıkarılıyor"
        case .notion: return "Notion'a gönderiliyor"
        }
    }

    static func subtitle(of step: PipelineProgress.Step) -> String {
        switch step {
        case .transcript: return "Whisper çıktısı temizleniyor"
        case .tasks: return "Linear issue'larıyla eşleştiriliyor"
        case .notion: return "Ekibin veritabanına yazılıyor"
        }
    }

    // MARK: Skeletons

    /// Content width inside the panel, for the skeleton bars' spec widths (100 %, 92 %, 61 %).
    private static let contentWidth = QTokens.Panel.width - 2 * QTokens.Panel.contentInset

    private func bar(_ fraction: CGFloat, delay: Double) -> some View {
        QSkeletonBar(delay: delay)
            .padding(.trailing, Self.contentWidth * (1 - fraction))
    }

    private var skeletons: some View {
        VStack(alignment: .leading, spacing: QTokens.Space.m + 1) {
            QSectionLabel(text: "Özet")
            bar(1, delay: 0)
            bar(0.92, delay: QTokens.Motion.shimmerStagger)
            bar(0.61, delay: 2 * QTokens.Motion.shimmerStagger)
            QSectionLabel(text: "Tasklar")
                .padding(.top, QTokens.Space.l)
            ForEach(0..<2, id: \.self) { index in
                HStack(spacing: QTokens.Space.l) {
                    RoundedRectangle(cornerRadius: QTokens.Radius.s, style: .continuous)
                        .fill(QTokens.Fill.primarySkeleton)
                        .frame(width: QTokens.Size.skeletonTagWidth, height: QTokens.Size.skeletonTagHeight)
                    QSkeletonBar(delay: Double(3 + index) * QTokens.Motion.shimmerStagger)
                        .padding(.trailing, index == 0 ? 0 : Self.contentWidth * 0.2)
                    Circle()
                        .fill(QTokens.Fill.neutralBadge)
                        .frame(width: QTokens.Size.skeletonTagHeight, height: QTokens.Size.skeletonTagHeight)
                }
                .frame(height: QTokens.Size.skeletonRow)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One of the three steps: status icon, title (live detail under the running one), result.
private struct PipelineStepRow: View {
    let title: String
    let subtitle: String?
    let detail: String?
    let state: PipelineProgress.StepState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: QTokens.Space.l) {
            icon
                .frame(width: QTokens.Size.stepIcon, height: QTokens.Size.stepIcon)
            VStack(alignment: .leading, spacing: QTokens.Space.xxs) {
                Text(title)
                    .qText(QTokens.Typography.bodyMedium)
                    .foregroundStyle(state == .pending ? QTokens.Text.tertiary : QTokens.Text.primary)
                if let subtitle {
                    Text(subtitle)
                        .qText(QTokens.Typography.caption)
                        .foregroundStyle(QTokens.Text.subtle)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            Spacer(minLength: QTokens.Space.m)
            if let detail {
                Text(detail)
                    .qText(QTokens.Typography.mono)
                    .foregroundStyle(QTokens.Text.tertiary)
            }
        }
        .padding(.horizontal, QTokens.Space.lx)
        .frame(height: QTokens.Size.stepRow)
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityState)
    }

    @ViewBuilder
    private var icon: some View {
        switch state {
        case .done:
            QIcon.check.image(size: QTokens.Size.iconSmall, weight: .bold)
                .foregroundStyle(QTokens.Palette.success)
                .frame(width: QTokens.Size.stepIcon, height: QTokens.Size.stepIcon)
                .background(Circle().fill(QTokens.Fill.successTint))
                .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity).animation(QTokens.Motion.release))
        case .running:
            QSpinner(size: QTokens.Size.spinnerLarge)
        case .pending, .skipped:
            Circle()
                .strokeBorder(QTokens.Fill.pendingRing, lineWidth: QTokens.Stroke.spinner)
                .frame(width: QTokens.Size.pendingRing, height: QTokens.Size.pendingRing)
        }
    }

    private var accessibilityState: String {
        switch state {
        case .done: return "Tamamlandı"
        case .running: return "Sürüyor"
        case .pending: return "Bekliyor"
        case .skipped: return "Atlandı"
        }
    }
}
