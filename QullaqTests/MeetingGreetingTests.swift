//
//  MeetingGreetingTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class MeetingGreetingTests: XCTestCase {
    private func app(_ bundleID: String, _ name: String = "App") -> InputApp {
        InputApp(name: name, bundleID: bundleID, pid: 42)
    }

    func testKnownMeetingAppsAreRecognized() {
        let cases: [(String, String)] = [
            ("us.zoom.xos", "Zoom"),
            ("us.zoom.xos.helper", "Zoom"),
            ("com.microsoft.teams2", "Microsoft Teams"),
            ("com.cisco.webexmeetingsapp", "Webex"),
            ("Cisco-Systems.Spark", "Webex"),
            ("com.apple.FaceTime", "FaceTime"),
            ("com.apple.avconferenced", "FaceTime"),
            ("com.tinyspeck.slackmacgap.helper", "Slack"),
        ]
        for (bundleID, name) in cases {
            XCTAssertEqual(MeetingApps.classify([app(bundleID)], meetOpenInBrowser: false), .meeting(name), bundleID)
        }
    }

    func testBrowserIsAMeetingOnlyWithMeetEvidence() {
        let chrome = app("com.google.Chrome.helper", "Google Chrome Helper")
        XCTAssertEqual(MeetingApps.classify([chrome], meetOpenInBrowser: true), .meeting("Google Meet · Google Chrome"))
        XCTAssertEqual(MeetingApps.classify([chrome], meetOpenInBrowser: false), .other("Google Chrome"))
        XCTAssertEqual(MeetingApps.classify([app("com.apple.WebKit.GPU")], meetOpenInBrowser: true), .meeting("Google Meet · Safari"))
    }

    func testOtherAppsAndNothing() {
        XCTAssertEqual(MeetingApps.classify([app("com.apple.VoiceMemos", "Sesli Notlar")], meetOpenInBrowser: true), .other("Sesli Notlar"))
        XCTAssertEqual(MeetingApps.classify([], meetOpenInBrowser: false), .unknown)
        XCTAssertEqual(MeetingApps.classify([app("", "PID 87315")], meetOpenInBrowser: false), .unknown)
        XCTAssertEqual(MeetingPrompt(trigger: .microphone(.unknown), event: nil).detail, "Bir uygulama mikrofonu kullanıyor")
        // A meeting app wins over anything else using the mic at the same time.
        XCTAssertEqual(MeetingApps.classify([app("com.apple.VoiceMemos", "Sesli Notlar"), app("us.zoom.xos")], meetOpenInBrowser: false), .meeting("Zoom"))
    }

    func testMeetEvidenceHelpers() {
        XCTAssertTrue(MeetingApps.isGoogleMeetLink("https://meet.google.com/abc-defg-hij"))
        XCTAssertFalse(MeetingApps.isGoogleMeetLink("https://zoom.us/j/1"))
        XCTAssertFalse(MeetingApps.isGoogleMeetLink(nil))
        XCTAssertTrue(MeetingApps.looksLikeMeetTitle("Meet - abc-defg-hij"))
        XCTAssertTrue(MeetingApps.looksLikeMeetTitle("Meet – Haftalık senkron"))
        XCTAssertFalse(MeetingApps.looksLikeMeetTitle("Meeting notes - Google Docs"))
    }

    func testWarmAndSoftCopy() {
        let warm = MeetingPrompt(trigger: .microphone(.meeting("Zoom")), event: nil)
        XCTAssertTrue(warm.isWarm)
        XCTAssertEqual(warm.headline, "Selam 👋 Toplantıdaysan dinlemeye başlayabilirim")
        XCTAssertEqual(warm.detail, "Zoom mikrofonu kullanıyor")

        let soft = MeetingPrompt(trigger: .microphone(.other("Sesli Notlar")), event: nil)
        XCTAssertFalse(soft.isWarm)
        XCTAssertEqual(soft.headline, "Mikrofon açıldı, toplantıysa dinleyebilirim")
        XCTAssertEqual(soft.detail, "Sesli Notlar mikrofonu kullanıyor")

        let event = CalendarEventInfo(id: "e", title: "Sprint planning", start: Date(), end: Date(),
                                      attendees: [CalendarAttendee(name: "Sara Yılmaz", email: nil)])
        let calendar = MeetingPrompt(trigger: .calendar, event: event)
        XCTAssertTrue(calendar.isWarm)
        XCTAssertEqual(calendar.detail, "Sara ile Sprint planning")
    }

    func testGreetingClosesAfterTwentySeconds() {
        let shown = Date(timeIntervalSince1970: 1_000)
        let prompt = MeetingPrompt(trigger: .calendar, event: nil, shownAt: shown)
        XCTAssertEqual(MeetingPrompt.duration, 20)
        XCTAssertEqual(prompt.expiresAt, shown.addingTimeInterval(20))
    }

    func testSystemSpeechServicesAreNotMeetingTriggers() {
        XCTAssertTrue(MeetingApps.isSystemSpeechService("com.apple.CoreSpeech"))
        XCTAssertTrue(MeetingApps.isSystemSpeechService("com.apple.assistantd"))
        XCTAssertFalse(MeetingApps.isSystemSpeechService("com.apple.FaceTime"))
        XCTAssertFalse(MeetingApps.isSystemSpeechService("us.zoom.xos"))
    }
}
