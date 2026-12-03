//
//  AppDelegate.swift
//  Qullaq
//
//  Window bootstrap adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: AppDelegate?

    private var windowManager: WindowManager?
    private var screenObserver: ScreenObserver?

    var windowController: NotchWindowController? { windowManager?.windowController }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self

        guard ensureSingleInstance() else {
            NSApplication.shared.terminate(nil)
            return
        }

        NSApplication.shared.setActivationPolicy(.accessory)

        AppEnvironment.shared.bootstrap()

        windowManager = WindowManager()
        _ = windowManager?.setupNotchWindow()

        screenObserver = ScreenObserver { [weak self] in
            Task { @MainActor in
                _ = self?.windowManager?.setupNotchWindow()
            }
        }
    }

    /// Recreate the panel, e.g. after the user picks another screen.
    func rebuildNotchWindow() {
        _ = windowManager?.setupNotchWindow()
    }

    func applicationWillTerminate(_ notification: Notification) {
        AppEnvironment.shared.recorder.emergencyStop()
        screenObserver = nil
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // qullaq:// deep links for shortcuts and scripts:
        //   qullaq://listen                      start listening to the current meeting
        //   qullaq://open/home|history|settings  open the panel on a screen
        //   qullaq://open/session/<uuid>         open a saved session
        for url in urls where url.scheme == "qullaq" {
            switch url.host {
            case "listen":
                AppEnvironment.shared.recorder.start(mode: .meeting, event: AppEnvironment.shared.calendar.currentOrNextEvent)
            case "open":
                // qullaq://open/session/<uuid> opens a saved session.
                if url.pathComponents.dropFirst().first == "session", let id = UUID(uuidString: url.lastPathComponent) {
                    NotchRouter.shared.open(.session(id), reason: .click)
                } else {
                    let screens: [String: NotchContent] = ["home": .home, "history": .history, "settings": .settings]
                    NotchRouter.shared.open(screens[url.lastPathComponent] ?? .home, reason: .click)
                }
            default:
                break
            }
        }
    }

    private func ensureSingleInstance() -> Bool {
        let bundleID = Bundle.main.bundleIdentifier ?? "com.qullaq.app"
        let others = NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == bundleID && $0.processIdentifier != getpid()
        }
        if let existing = others.first {
            existing.activate()
            return false
        }
        return true
    }
}
