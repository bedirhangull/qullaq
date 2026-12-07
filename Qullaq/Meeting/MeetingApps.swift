//
//  MeetingApps.swift
//  Qullaq
//
//  Which app opened the microphone, and whether that looks like a meeting. Known meeting apps
//  (and a browser with Google Meet open) get the warm greeting; anything else a softer one.
//

import AppKit
import CoreGraphics
import Foundation

/// An app using audio input right now.
struct InputApp: Equatable, Hashable, Sendable {
    var name: String
    var bundleID: String
    var pid: pid_t
}

enum MeetingApps {
    enum Kind: Equatable {
        /// Zoom, Teams, Webex, FaceTime, Slack (a huddle), or a browser with Google Meet open.
        case meeting(String)
        /// Some other app (dictation, voice memos, a browser without Meet).
        case other(String)
        case unknown
    }

    /// Bundle ID prefixes of dedicated meeting apps → display name. Helper processes
    /// ("us.zoom.xos.helper") and newer variants ("com.microsoft.teams2") share the prefix.
    static let meetingApps: [(prefix: String, name: String)] = [
        ("us.zoom", "Zoom"),
        ("com.microsoft.teams", "Microsoft Teams"),
        ("com.cisco.webex", "Webex"),
        ("com.webex", "Webex"),
        ("Cisco-Systems.Spark", "Webex"),
        ("com.apple.FaceTime", "FaceTime"),
        // FaceTime calls capture through the conferencing daemon.
        ("com.apple.avconferenced", "FaceTime"),
        ("com.tinyspeck.slackmacgap", "Slack"),
    ]

    static let browsers: [(prefix: String, name: String)] = [
        ("com.google.Chrome", "Google Chrome"),
        ("com.apple.Safari", "Safari"),
        // Safari captures media in WebKit's GPU process.
        ("com.apple.WebKit", "Safari"),
        ("org.mozilla.firefox", "Firefox"),
        ("com.microsoft.edgemac", "Microsoft Edge"),
        ("company.thebrowser.Browser", "Arc"),
        ("com.brave.Browser", "Brave"),
        ("com.operasoftware.Opera", "Opera"),
        ("com.vivaldi.Vivaldi", "Vivaldi"),
    ]

    /// System speech services (Siri, "Hey Siri", dictation) open the mic for a moment on their own;
    /// they are never a meeting and must not use up the greeting's cooldown.
    static let systemSpeechServices = [
        "com.apple.CoreSpeech",
        "com.apple.corespeechd",
        "com.apple.SpeechRecognitionCore",
        "com.apple.assistantd",
        "com.apple.Siri",
        "com.apple.siri",
        "com.apple.DictationIM",
        "com.apple.dictation",
    ]

    static func isSystemSpeechService(_ bundleID: String) -> Bool {
        systemSpeechServices.contains { bundleID.hasPrefix($0) }
    }

    /// macOS daemons without a bundle ID that keep audio input open on their own, such as
    /// /usr/libexec/historicalaudiod. They are never someone's call, and counting them made the
    /// mic look busy all the time (repeated greetings, auto-record never seeing the call end).
    static func isSystemDaemon(bundleID: String, executablePath: String?) -> Bool {
        guard bundleID.isEmpty, let path = executablePath else { return false }
        return path.hasPrefix("/usr/libexec/") || path.hasPrefix("/usr/sbin/") || path.hasPrefix("/System/Library/")
    }

    static func match(_ bundleID: String, in table: [(prefix: String, name: String)]) -> String? {
        // Plain prefix: "com.microsoft.teams" covers teams2, "com.cisco.webex" covers webexmeetingsapp.
        table.first { bundleID.hasPrefix($0.prefix) }?.name
    }

    /// Classifies the apps using the mic. `meetOpenInBrowser` says whether there is evidence of a
    /// Google Meet call (a calendar link or a "Meet" window title); without it a browser is "other".
    static func classify(_ apps: [InputApp], meetOpenInBrowser: Bool) -> Kind {
        for app in apps {
            if let name = match(app.bundleID, in: meetingApps) { return .meeting(name) }
        }
        if meetOpenInBrowser, let browser = apps.lazy.compactMap({ match($0.bundleID, in: browsers) }).first {
            return .meeting("Google Meet · \(browser)")
        }
        if let first = apps.first {
            // Processes without an app bundle only have "PID 123" as a name; say "an app" instead.
            let name = match(first.bundleID, in: browsers) ?? first.name
            return name.hasPrefix("PID ") ? .unknown : .other(name)
        }
        return .unknown
    }

    static func isBrowser(_ app: InputApp) -> Bool {
        match(app.bundleID, in: browsers) != nil
    }

    static func isGoogleMeetLink(_ link: String?) -> Bool {
        link?.localizedCaseInsensitiveContains("meet.google.com") ?? false
    }

    /// Window titles that look like a Google Meet tab ("Meet - abc-defg-hij", "Meet – Daily").
    static func looksLikeMeetTitle(_ title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespaces)
        return trimmed.hasPrefix("Meet -") || trimmed.hasPrefix("Meet –") || trimmed.hasPrefix("Meet:")
            || trimmed.localizedCaseInsensitiveContains("meet.google.com")
            || trimmed.localizedCaseInsensitiveContains("Google Meet")
    }

    /// Titles of on-screen browser windows. macOS only shares other apps' window titles with
    /// Screen Recording permission, which Qullaq does not ask for; without it this is empty.
    static func browserWindowTitles() -> [String] {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let browserNames = Set(browsers.map(\.name))
        return windows.compactMap { window in
            guard let owner = window[kCGWindowOwnerName as String] as? String, browserNames.contains(owner) else { return nil }
            return window[kCGWindowName as String] as? String
        }
    }
}
