//
//  FinishConfirmation.swift
//  Qullaq
//
//  "Bitir" asks once before ending a recording: the first click arms it ("Emin misin? Bitir"),
//  a second click within `QTokens.Motion.finishConfirmWindow` ends the recording, and after that
//  window it goes back to "Bitir". A key press never counts. Auto-record end and deep links call
//  `MeetingRecorder.stop` directly and are not affected.
//

import Foundation

struct FinishConfirmation: Equatable {
    enum Action: Equatable {
        /// First click: show "Emin misin? Bitir".
        case arm
        /// Second click inside the window: end the recording.
        case finish
        /// A key press, or anything that is not a click: do nothing.
        case ignore
    }

    let window: Double
    private(set) var armedAt: Date?

    init(window: Double = QTokens.Motion.finishConfirmWindow) {
        self.window = window
    }

    func isArmed(at now: Date) -> Bool {
        guard let armedAt else { return false }
        return now.timeIntervalSince(armedAt) < window
    }

    /// Only a mouse click acts: a key press (Space or Return on a focused button) is ignored.
    mutating func tap(at now: Date, kind: StopTrigger.Kind) -> Action {
        guard kind == .mouse else { return .ignore }
        if isArmed(at: now) {
            armedAt = nil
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
