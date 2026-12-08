//
//  AppDelegate.swift
//  Qullaq
//
//  Window bootstrap adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import os.log
import SwiftUI

private let appLogger = Logger(subsystem: "com.qullaq.app", category: "App")

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: AppDelegate?

    private var windowManager: WindowManager?
    private var screenObserver: ScreenObserver?
    private var statusItem: StatusItemController?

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
        rebuildNotchWindow()

        screenObserver = ScreenObserver { [weak self] in
            Task { @MainActor in
                self?.rebuildNotchWindow()
            }
        }
    }

    /// Recreate the panel, e.g. after the user picks another screen.
    func rebuildNotchWindow() {
        _ = windowManager?.setupNotchWindow()
        updateStatusItem()
    }

    /// The menu bar ear exists only while the panel lives on a screen without a notch.
    private func updateStatusItem() {
        let needsItem = windowController.map { !$0.viewModel.hasPhysicalNotch } ?? false
        if needsItem, statusItem == nil {
            statusItem = StatusItemController { [weak self] in self?.toggleFromStatusItem() }
        } else if !needsItem, let statusItem {
            statusItem.remove()
            self.statusItem = nil
        }
    }

    private func toggleFromStatusItem() {
        guard let viewModel = windowController?.viewModel else { return }
        if viewModel.status == .opened {
            viewModel.close()
        } else {
            NotchRouter.shared.open(AppEnvironment.shared.recorder.preferredContent, reason: .click)
        }
    }

    // Activation changes, logged so focus tests can tell whether qullaq really stays active.
    func applicationDidBecomeActive(_ notification: Notification) {
        appLogger.info("App became active (recording keyboard block: \(AppEnvironment.shared.recorder.blocksPanelKeyboard))")
    }

    func applicationDidResignActive(_ notification: Notification) {
        appLogger.info("App resigned active")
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
                    let screens: [String: NotchContent] = ["home": .home, "setup": .setup, "history": .history, "settings": .settings]
                    NotchRouter.shared.open(screens[url.lastPathComponent] ?? .home, reason: .click)
                }
            #if DEBUG
            case "debug":
                // qullaq://debug/kit opens the design kit; qullaq://debug/kit-snapshot?dir=<path> writes PNGs;
                // qullaq://debug/notch?state=<closed state> forces the closed notch (see ClosedNotchDebug).
                if url.lastPathComponent == "notch" {
                    ClosedNotchDebug.shared.apply(url)
                } else if url.lastPathComponent == "autorecord" {
                    // qullaq://debug/autorecord?in=10&minutes=2&link=1: a calendar event to auto-record.
                    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
                    // ?cancel=1 presses "İptal" on the countdown.
                    if value("cancel") == "1" {
                        AppEnvironment.shared.meetingWatcher.cancelAutoRecording()
                        continue
                    }
                    AppEnvironment.shared.meetingWatcher.debugAddEvent(
                        startingIn: value("in").flatMap(Double.init) ?? 10,
                        minutes: value("minutes").flatMap(Double.init) ?? 2,
                        withLink: value("link") != "0"
                    )
                } else if url.lastPathComponent == "record" {
                    // qullaq://debug/record?mode=meeting|room&echo=on|off|auto: a test recording that never
                    // reaches Claude, Linear or Notion (TestRecording).
                    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
                    func value(_ name: String) -> String? { items.first(where: { $0.name == name })?.value }
                    AppEnvironment.shared.recorder.debugRecord(
                        mode: value("mode") == "room" ? .room : .meeting,
                        echo: value("echo").flatMap(EchoCancellationMode.init(rawValue:))
                    )
                } else if url.lastPathComponent == "stop" {
                    // qullaq://debug/stop: "Bitir" for scripts.
                    AppEnvironment.shared.recorder.stop(trigger: .deepLink("qullaq://debug/stop"))
                } else if url.lastPathComponent == "processing" {
                    // qullaq://debug/processing?step=1…3 (0 = back to idle): the processing screen.
                    let step = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "step" })?.value.flatMap(Int.init) ?? 1
                    AppEnvironment.shared.recorder.debugShowPipeline(step: step)
                } else if url.lastPathComponent == "greeting" {
                    // qullaq://debug/greeting[?soft=1]: the welcome card for a sample meeting.
                    AppEnvironment.shared.meetingWatcher.debugShowSample(warm: !url.absoluteString.contains("soft=1"))
                } else if url.lastPathComponent == "kit-snapshot" {
                    let dir = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "dir" })?.value ?? NSTemporaryDirectory()
                    DesignKitWindow.shared.snapshot(to: URL(fileURLWithPath: dir, isDirectory: true))
                } else {
                    DesignKitWindow.shared.show()
                }
            #endif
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
