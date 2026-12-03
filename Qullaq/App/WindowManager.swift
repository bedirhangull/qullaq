//
//  WindowManager.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "Window")

@MainActor
final class WindowManager {
    private(set) var windowController: NotchWindowController?

    /// Set up or recreate the notch window on the selected screen.
    func setupNotchWindow() -> NotchWindowController? {
        let selector = ScreenSelector.shared
        selector.refreshScreens()

        guard let screen = selector.selectedScreen else {
            logger.warning("No screen found")
            return nil
        }

        if let existing = windowController {
            existing.window?.orderOut(nil)
            existing.window?.close()
            windowController = nil
        }

        windowController = NotchWindowController(screen: screen)
        windowController?.showWindow(nil)
        return windowController
    }
}
