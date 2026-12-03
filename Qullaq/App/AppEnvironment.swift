//
//  AppEnvironment.swift
//  Qullaq
//
//  One place that owns the long-lived services.
//

import Foundation

@MainActor
final class AppEnvironment {
    static let shared = AppEnvironment()

    let settings = AppSettings.shared
    let store = SessionStore()
    let calendar = CalendarService()
    let linear = LinearService()
    let claude = ClaudeService()
    let notion = NotionService()
    let whisper = WhisperModelManager()
    let micActivity = MicActivityMonitor()
    lazy var recorder = MeetingRecorder(environment: self)
    lazy var meetingWatcher = MeetingWatcher(environment: self)

    private init() {}

    /// True inside the unit-test host (the tests run inside the app).
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func bootstrap() {
        // The test host must not touch the user's sessions (loading writes recovered ones back),
        // analyze them, or start the meeting watcher (which can auto-record).
        guard !Self.isRunningTests else { return }
        store.load()
        calendar.refreshAuthorization()
        linear.restore()
        notion.restore()
        Task { await claude.refreshStatus() }
        whisper.refreshInstalledState()
        if settings.preloadWhisperOnLaunch {
            whisper.prepareInBackground()
        }
        meetingWatcher.start()
        recorder.recoverInterruptedSessions()
    }
}
