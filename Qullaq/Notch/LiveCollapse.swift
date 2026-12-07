//
//  LiveCollapse.swift
//  Qullaq
//
//  While recording, the live panel does not stay open over the user's work: it folds back into
//  the closed notch (which keeps the recording indicator) a few seconds after it opened, or
//  shortly after the cursor leaves it. Only a click on the notch opens it again; hovering does
//  not. A test recording ended by itself on 2026-12-07 while the 520 × 620 pt panel sat open over
//  the screen and the user clicked around under it.
//

import Foundation

enum LiveCollapse {
    enum Trigger: Equatable {
        /// The panel opened (or its content changed) while recording.
        case opened
        /// The cursor left the open panel.
        case cursorLeft
    }

    /// Seconds until the panel should fold back, or nil to leave it open. Applies only while a
    /// recording runs and the panel shows the live screen; any other screen the user went to by
    /// hand stays open as before. A panel with the cursor on it waits for the cursor to leave.
    static func delay(
        for trigger: Trigger,
        isRecording: Bool,
        content: NotchContent,
        cursorInside: Bool,
        afterOpen: Double = QTokens.Motion.liveCollapseAfterOpen,
        afterExit: Double = QTokens.Motion.liveCollapseAfterExit
    ) -> Double? {
        guard isRecording, content == .live, !cursorInside else { return nil }
        switch trigger {
        case .opened: return afterOpen
        case .cursorLeft: return afterExit
        }
    }

    /// Whether a pending collapse still applies when its timer fires.
    static func shouldCollapse(isOpened: Bool, isRecording: Bool, content: NotchContent, cursorInside: Bool) -> Bool {
        isOpened && isRecording && content == .live && !cursorInside
    }

    /// Hovering the closed notch opens it only when no recording runs: during a recording the
    /// live screen opens on a click.
    static func allowsHoverOpen(isRecording: Bool) -> Bool {
        !isRecording
    }
}
