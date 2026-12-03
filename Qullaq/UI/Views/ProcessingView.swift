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
            HStack(spacing: 12) {
                PurpleSpinner(size: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(recorder.currentSession?.title ?? "Toplantı")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Q.text)
                        .lineLimit(1)
                    Text(message)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Q.purpleHot)
                        .lineLimit(1)
                        .contentTransition(.opacity)
                        .animation(.smooth, value: message)
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                ForEach(steps) { step in
                    HStack(spacing: 10) {
                        ZStack {
                            if step.id < currentStep {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Q.purpleHot)
                            } else if step.id == currentStep {
                                PulsingDot(size: 9)
                            } else {
                                Circle().strokeBorder(Q.textFaint, lineWidth: 1.5)
                                    .frame(width: 11, height: 11)
                            }
                        }
                        .frame(width: 16)
                        Text(step.title)
                            .font(.system(size: 12, weight: step.id == currentStep ? .bold : .medium))
                            .foregroundStyle(step.id <= currentStep ? Q.text : Q.textFaint)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Q.card))

            Text("Bitince çentik seni çağıracak — başka işine dönebilirsin.")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Q.textFaint)
            Spacer(minLength: 0)
        }
        .onChange(of: recorder.phase) { _, phase in
            if phase == .idle, case .processing = viewModel.content {
                viewModel.show(recorder.preferredContent)
            }
        }
    }
}
