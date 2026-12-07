//
//  FinishConfirmation.swift
//  Qullaq
//
//  "Bitir" asks once before ending a recording: the first click arms it ("Emin misin? Bitir"),
//  a second click between `finishConfirmMinGap` (1 s) and `finishConfirmWindow` (3 s) after
//  that ends the recording, and after the window it goes back to "Bitir". Clicks inside the
//  first second are ignored (a double click armed and finished in 0.29 s and 0.59 s in the
//  2026-12-07 tests). A key press never counts. Auto-record end and deep links call
//  `MeetingRecorder.stop` directly and are not affected.
//

import Foundation

struct FinishConfirmation: Equatable {
    enum Action: Equatable {
        /// First click: show "Emin misin? Bitir".
        case arm
        /// Second click inside the window: end the recording.
        case finish
        /// A key press, anything that is not a click, or a click too soon after arming: do nothing.
        case ignore
    }

    let window: Double
    let minimumGap: Double
    private(set) var armedAt: Date?

    init(window: Double = QTokens.Motion.finishConfirmWindow, minimumGap: Double = QTokens.Motion.finishConfirmMinGap) {
        self.window = window
        self.minimumGap = minimumGap
    }

    func isArmed(at now: Date) -> Bool {
        guard let armedAt else { return false }
        return now.timeIntervalSince(armedAt) < window
    }

    /// Only a mouse click acts: a key press (Space or Return on a focused button) is ignored.
    mutating func tap(at now: Date, kind: StopTrigger.Kind) -> Action {
        guard kind == .mouse else { return .ignore }
        if isArmed(at: now), let armedAt {
            // Too soon: the second half of a double click. Stays armed; the window keeps running.
            guard now.timeIntervalSince(armedAt) >= minimumGap else { return .ignore }
            self.armedAt = nil
            return .finish
        }
        armedAt = now
        return .arm
    }

    /// Goes back to "Bitir" once the window has passed. Returns whether it changed.
    @discardableResult
    mutating func expire(at now: Date) -> Bool {
        guard armedAt != nil, !isArmed(at: now) else { return false }
        armedAt = nil
        return true
    }

    mutating func reset() {
        armedAt = nil
    }
}
