//
//  ClosedNotchState.swift
//  Qullaq
//
//  What the closed notch shows on its two wings (design/Qullaq.dc.html, "Kapalı notch
//  durumları" 1a–1e, plus a failed state the spec does not cover).
//

import CoreGraphics
import Foundation

enum ClosedNotchState: Equatable {
    /// 1a: nothing drawn; the shape matches the hardware notch.
    case idle
    /// 1b: a meeting or the microphone was detected; logo on the right wing.
    case detected
    /// 1c: pulse dot + timer left, mini wave + logo right.
    case recording
    /// 1d: spinner + "n/3" left, logo right. `step` is nil while capture is still starting.
    case processing(step: Int?)
    /// 1e: "Bitti" left, task count right; collapses to idle after `QTokens.Motion.doneHold`.
    case done(DoneSummary)
    /// Not in the spec: the recorder failed. Error mark + "Hata" left, logo right; stays until
    /// the user acts.
    case failed

    struct DoneSummary: Equatable {
        var taskCount: Int
        /// Every task has a Notion page.
        var sentToNotion: Bool
    }

    /// Steps of the closed "n/3" counter, matching the processing panel's three rows.
    static let processingStepCount = 3

    /// Identity of the layout, ignoring the values inside it (a new step number rolls in place;
    /// a new state materializes).
    enum Kind: Hashable {
        case idle, detected, recording, processing, done, failed
    }

    var kind: Kind {
        switch self {
        case .idle: return .idle
        case .detected: return .detected
        case .recording: return .recording
        case .processing: return .processing
        case .done: return .done
        case .failed: return .failed
        }
    }

    /// Extra width on each side of the hardware notch.
    var wing: CGFloat {
        switch self {
        case .idle: return QTokens.Panel.Wing.idle
        case .detected: return QTokens.Panel.Wing.detected
        case .recording: return QTokens.Panel.Wing.recording
        case .processing: return QTokens.Panel.Wing.processing
        case .done: return QTokens.Panel.Wing.done
        case .failed: return QTokens.Panel.Wing.failed
        }
    }

    // MARK: - Resolving

    /// The state for the recorder's phase, a pending meeting prompt and a finished session the
    /// user has not seen yet (nil once its "done" moment has passed).
    static func resolve(phase: MeetingRecorder.Phase, hasPrompt: Bool, done: DoneSummary?) -> ClosedNotchState {
        switch phase {
        case .preparing: return .processing(step: nil)
        case .recording: return .recording
        case .finishing, .analyzing: return .processing(step: processingStep(for: phase))
        case .failed: return .failed
        case .idle:
            if hasPrompt { return .detected }
            if let done { return .done(done) }
            return .idle
        }
    }

    /// 1 = transcript (finish Whisper, Linear, clean up), 2 = tasks (Claude extraction),
    /// 3 = Notion. Read from the recorder's progress message, like `ProcessingView`.
    static func processingStep(for phase: MeetingRecorder.Phase) -> Int? {
        switch phase {
        case .finishing:
            return 1
        case .analyzing(let message):
            let lower = message.lowercased()
            if lower.contains("notion") { return 3 }
            if lower.contains("parça") || lower.contains("bağlam") { return 2 }
            if lower.contains("claude"), !lower.contains("kontrol") { return 2 }
            return 1
        default:
            return nil
        }
    }

    // MARK: - Copy

    /// Right wing of the done state, longest first: "6 task · Notion", then "6 task".
    static func doneDetails(_ summary: DoneSummary) -> [String] {
        guard summary.taskCount > 0 else { return ["Task yok"] }
        let count = "\(summary.taskCount) task"
        return summary.sentToNotion ? ["\(count) · Notion", count] : [count]
    }

    static func stepText(_ step: Int) -> String {
        "\(step)/\(processingStepCount)"
    }
}
