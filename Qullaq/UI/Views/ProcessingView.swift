//
//  ProcessingView.swift
//  Qullaq
//
//  Session ended → finish transcription → fetch Linear tasks → chunk → Claude.
//

import SwiftUI

struct ProcessingView: View {
    @ObservedObject var viewModel: NotchViewModel
    @ObservedObject private var recorder = AppEnvironment.shared.recorder

    private struct Step: Identifiable {
        let id: Int
        let title: String
    }

    private let steps = [
        Step(id: 0, title: "Kalan ses yazıya dökülüyor"),
        Step(id: 1, title: "Linear görevlerin alınıyor"),
        Step(id: 2, title: "Metin parçalanıyor"),
        Step(id: 3, title: "Claude görev bağlamını çıkarıyor"),
    ]

    /// Index of the step that is running now.
    private var currentStep: Int {
        switch recorder.phase {
        case .finishing: return 0
        case .analyzing(let message):
            let lower = message.lowercased()
            if lower.contains("linear") { return 1 }
            if lower.contains("parça") && !lower.contains("claude") { return 2 }
            if lower.contains("claude") && lower.contains("kontrol") { return 1 }
            return 3
        case .idle: return steps.count
        default: return 0
        }
    }

    private var message: String {
        switch recorder.phase {
        case .finishing(let text), .analyzing(let text), .preparing(let text): return text
        case .failed(let text): return text
        case .recording: return "Dinliyorum"
        case .idle: return "Hazır"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(recorder.currentSession?.title ?? "Toplantı")
                    .font(Q.Font.title)
                    .foregroundStyle(Q.text)
                    .lineLimit(1)
                Text(message)
                    .font(Q.Font.caption)
                    .foregroundStyle(Q.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.opacity)
                    .animation(Q.enter, value: message)
            }

            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(steps) { step in
                        StepRow(title: step.title, state: state(of: step))
                    }
                }
            }

            Text("Bitince çentik seni çağırır, başka işine dönebilirsin.")
                .font(Q.Font.caption)
                .foregroundStyle(Q.textTertiary)
            Spacer(minLength: 0)
        }
        .onChange(of: recorder.phase) { _, phase in
            if phase == .idle, case .processing = viewModel.content {
                viewModel.show(recorder.preferredContent)
            }
        }
    }

    private func state(of step: Step) -> StepRow.State {
        if step.id < currentStep { return .done }
        if step.id == currentStep { return .current }
        return .pending
    }
}

private struct StepRow: View {
    enum State {
        case done, current, pending
    }

    let title: String
    let state: State

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                switch state {
                case .done:
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Q.success)
                case .current:
                    Spinner(size: 12, color: Q.text)
                case .pending:
                    Circle()
                        .strokeBorder(Q.textTertiary, lineWidth: 1.25)
                        .frame(width: 10, height: 10)
                }
            }
            .frame(width: 16, height: 16)
            .transition(.opacity)
            .id(state)

            Text(title)
                .font(state == .current ? Q.Font.callout : Q.Font.body)
                .foregroundStyle(state == .current ? Q.text : (state == .done ? Q.textSecondary : Q.textTertiary))
        }
        .animation(Q.enter, value: state)
        .accessibilityElement(children: .combine)
        .accessibilityValue(accessibilityState)
    }

    private var accessibilityState: String {
        switch state {
        case .done: return "Tamamlandı"
        case .current: return "Sürüyor"
        case .pending: return "Bekliyor"
        }
    }
}
