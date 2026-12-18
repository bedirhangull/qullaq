//
//  ClosedNotchDebug.swift
//  Qullaq
//
//  DEBUG only: force a closed-notch state to check it against the spec without a real
//  meeting. `open "qullaq://debug/notch?state=recording"`; states: idle, detected, recording,
//  processing (&step=1…3), done (&tasks=6&notion=1), failed; `state=off` hands back to the
//  recorder; `close=1` closes the open panel (to capture the closing morph). The waveform and
//  timer run on fake input while a state is forced.
//

#if DEBUG
import Combine
import Foundation

@MainActor
final class ClosedNotchDebug: ObservableObject {
    static let shared = ClosedNotchDebug()

    @Published private(set) var forced: ClosedNotchState?
    private(set) var start = Date()

    func apply(_ url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
        if value("close") == "1" {
            NotchRouter.shared.close()
            return
        }
        let state: ClosedNotchState?
        switch value("state") {
        case "idle": state = .idle
        case "detected": state = .detected
        case "recording": state = .recording
        case "processing": state = .processing(step: value("step").flatMap(Int.init))
        case "done":
            state = .done(.init(taskCount: value("tasks").flatMap(Int.init) ?? 6, sentToNotion: value("notion") != "0"))
        case "failed": state = .failed
        default: state = nil
        }
        if state?.kind == .recording, forced?.kind != .recording {
            // Start the fake timer a little in, like the spec's 12:48.
            start = Date().addingTimeInterval(-(value("seconds").flatMap(Double.init) ?? 768))
        }
        forced = state
    }

    /// A speech-like level for the mini wave.
    func level() -> Float {
        let t = Date().timeIntervalSinceReferenceDate
        return Float(0.5 + 0.45 * sin(t * 6.4) * sin(t * 1.1))
    }
}
#endif
