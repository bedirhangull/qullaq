//
//  AppSettings.swift
//  Qullaq
//
//  User preferences backed by UserDefaults. Secrets live in Keychain instead.
//

import Combine
import Foundation

enum ClaudeMode: String, CaseIterable, Identifiable, Codable {
    /// Shell out to the official `claude` CLI and use the user's Claude login.
    case claudeCode
    /// Call the Claude API directly with an API key (or an `ant auth login` token).
    case apiKey

    var id: String { rawValue }
    var label: String {
        switch self {
        case .claudeCode: return "Claude Code girişi"
        case .apiKey: return "API anahtarı"
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    /// WhisperKit model variant, e.g. "large-v3-v20240930_turbo".
    @Published var whisperModel: String { didSet { defaults.set(whisperModel, forKey: "whisperModel") } }
    /// "tr" or "en". "auto" (the old default) reads as "tr", see `whisperLanguage`.
    @Published var transcriptionLanguage: String { didSet { defaults.set(transcriptionLanguage, forKey: "transcriptionLanguage") } }
    @Published var claudeMode: ClaudeMode { didSet { defaults.set(claudeMode.rawValue, forKey: "claudeMode") } }
    @Published var claudeModel: String { didSet { defaults.set(claudeModel, forKey: "claudeModel") } }
    /// "low" | "medium" | "high" | "xhigh" | "max"
    @Published var claudeEffort: String { didSet { defaults.set(claudeEffort, forKey: "claudeEffort") } }
    /// Model and effort for the post-session transcript cleanup pass (separate from analysis).
    @Published var cleanupModel: String { didSet { defaults.set(cleanupModel, forKey: "cleanupModel") } }
    @Published var cleanupEffort: String { didSet { defaults.set(cleanupEffort, forKey: "cleanupEffort") } }
    /// The team's Notion task database (dashed UUID); empty = not set.
    @Published var notionDatabaseID: String { didSet { defaults.set(notionDatabaseID, forKey: "notionDatabaseID") } }
    /// Send a session's tasks to Notion automatically once the analysis is done.
    @Published var notionAutoSend: Bool { didSet { defaults.set(notionAutoSend, forKey: "notionAutoSend") } }
    /// OAuth client ID of the user's Linear OAuth application.
    @Published var linearClientID: String { didSet { defaults.set(linearClientID, forKey: "linearClientID") } }
    /// Team new issues are created in; nil = the issue's team or the first team.
    @Published var linearDefaultTeamID: String? { didSet { defaults.set(linearDefaultTeamID, forKey: "linearDefaultTeamID") } }
    /// Also pull active issues assigned to the meeting's attendees.
    @Published var includeAttendeeIssues: Bool { didSet { defaults.set(includeAttendeeIssues, forKey: "includeAttendeeIssues") } }
    @Published var openOnHover: Bool { didSet { defaults.set(openOnHover, forKey: "openOnHover") } }
    /// Pop the notch when a calendar meeting starts or another app grabs the microphone.
    @Published var autoPromptOnMeeting: Bool { didSet { defaults.set(autoPromptOnMeeting, forKey: "autoPromptOnMeeting") } }
    /// Record calendar meetings on their own after a short countdown (on by default, also for
    /// existing users: the key is only registered, never migrated).
    @Published var autoRecordCalendarMeetings: Bool { didSet { defaults.set(autoRecordCalendarMeetings, forKey: "autoRecordCalendarMeetings") } }
    /// Apple voice processing on the microphone (removes speaker echo; may lower other apps' volume).
    /// `.auto` turns it on for speakers and off for headphones.
    @Published var echoMode: EchoCancellationMode { didSet { defaults.set(echoMode.rawValue, forKey: "echoMode") } }
    @Published var preloadWhisperOnLaunch: Bool { didSet { defaults.set(preloadWhisperOnLaunch, forKey: "preloadWhisperOnLaunch") } }
    /// Display name used for the microphone speaker in transcripts.
    @Published var myName: String { didSet { defaults.set(myName, forKey: "myName") } }
    #if DEBUG
    /// DEBUG only, Ayarlar → Gelişmiş: "Linear'a gönder" shows what would be written instead of
    /// writing it. On by default; Release builds don't have it.
    @Published var linearDryRun: Bool { didSet { defaults.set(linearDryRun, forKey: "linearDryRun") } }
    #endif

    static let defaultWhisperModel = "large-v3-v20240930_turbo"
    static let defaultClaudeModel = "claude-opus-5-5"
    static let defaultCleanupModel = "claude-sonnet-5-5"
    static let defaultCleanupEffort = "medium"

    private init() {
        defaults.register(defaults: [
            "whisperModel": Self.defaultWhisperModel,
            "transcriptionLanguage": "tr",
            "claudeMode": ClaudeMode.claudeCode.rawValue,
            "claudeModel": Self.defaultClaudeModel,
            "claudeEffort": "high",
            "cleanupModel": Self.defaultCleanupModel,
            "cleanupEffort": Self.defaultCleanupEffort,
            "linearClientID": "",
            "notionDatabaseID": "",
            "notionAutoSend": true,
            "includeAttendeeIssues": true,
            "openOnHover": true,
            "autoPromptOnMeeting": true,
            "autoRecordCalendarMeetings": true,
            "preloadWhisperOnLaunch": false,
            "myName": "Ben",
        ])
        whisperModel = defaults.string(forKey: "whisperModel") ?? Self.defaultWhisperModel
        transcriptionLanguage = Self.lockedLanguage(defaults.string(forKey: "transcriptionLanguage"))
        claudeMode = ClaudeMode(rawValue: defaults.string(forKey: "claudeMode") ?? "") ?? .claudeCode
        claudeModel = defaults.string(forKey: "claudeModel") ?? Self.defaultClaudeModel
        claudeEffort = defaults.string(forKey: "claudeEffort") ?? "high"
        cleanupModel = defaults.string(forKey: "cleanupModel") ?? Self.defaultCleanupModel
        cleanupEffort = defaults.string(forKey: "cleanupEffort") ?? Self.defaultCleanupEffort
        linearClientID = defaults.string(forKey: "linearClientID") ?? ""
        notionDatabaseID = defaults.string(forKey: "notionDatabaseID") ?? ""
        notionAutoSend = defaults.bool(forKey: "notionAutoSend")
        linearDefaultTeamID = defaults.string(forKey: "linearDefaultTeamID")
        includeAttendeeIssues = defaults.bool(forKey: "includeAttendeeIssues")
        openOnHover = defaults.bool(forKey: "openOnHover")
        autoPromptOnMeeting = defaults.bool(forKey: "autoPromptOnMeeting")
        autoRecordCalendarMeetings = defaults.bool(forKey: "autoRecordCalendarMeetings")
        echoMode = Self.migratedEchoMode(defaults)
        preloadWhisperOnLaunch = defaults.bool(forKey: "preloadWhisperOnLaunch")
        myName = defaults.string(forKey: "myName") ?? "Ben"
        #if DEBUG
        defaults.register(defaults: ["linearDryRun": true])
        linearDryRun = defaults.bool(forKey: "linearDryRun")
        #endif
    }

    /// Reads `echoMode`; the first time, maps the old `echoCancellation` toggle onto it
    /// (on → `.on`, off or never set → `.auto`) and drops the old key.
    nonisolated static func migratedEchoMode(_ defaults: UserDefaults) -> EchoCancellationMode {
        if let raw = defaults.string(forKey: "echoMode"), let mode = EchoCancellationMode(rawValue: raw) {
            return mode
        }
        let legacyOn = defaults.object(forKey: "echoCancellation") as? Bool ?? false
        let mode: EchoCancellationMode = legacyOn ? .on : .auto
        defaults.set(mode.rawValue, forKey: "echoMode")
        defaults.removeObject(forKey: "echoCancellation")
        return mode
    }

    /// Whisper language code. Never nil: detecting the language per chunk made Whisper write
    /// English sentences on noise in Turkish meetings (2026-12-07).
    var whisperLanguage: String? {
        Self.lockedLanguage(transcriptionLanguage)
    }

    /// "tr" or "en"; the retired "auto" and anything unknown become Turkish, the UI's language.
    nonisolated static func lockedLanguage(_ stored: String?) -> String {
        stored == "en" ? "en" : "tr"
    }

    /// Application Support/Qullaq, created on first use.
    nonisolated static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Qullaq", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
