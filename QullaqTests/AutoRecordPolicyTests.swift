//
//  AutoRecordPolicyTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class AutoRecordPolicyTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func event(_ id: String = "e", startOffset: TimeInterval = 0, minutes: Double = 30, link: String? = "https://meet.google.com/abc",
                       attendees: [String] = []) -> CalendarEventInfo {
        let start = t0.addingTimeInterval(startOffset)
        return CalendarEventInfo(id: id, title: "Sprint", start: start, end: start.addingTimeInterval(minutes * 60),
                                 attendees: attendees.map { CalendarAttendee(name: $0, email: nil) }, meetingURL: link)
    }

    private func pick(_ events: [CalendarEventInfo], at now: Date, handled: Set<String> = [], enabled: Bool = true, idle: Bool = true) -> String? {
        AutoRecordPolicy.eventToStart(events, now: now, handled: handled, enabled: enabled, recorderIdle: idle)?.id
    }

    // MARK: Start

    func testStartsWhenTheEventBegins() {
        let e = event()
        XCTAssertNil(pick([e], at: t0.addingTimeInterval(-1)), "not before it starts")
        XCTAssertEqual(pick([e], at: t0), "e")
        XCTAssertNil(pick([e], at: e.end), "not after it ends")
    }

    func testWakingInTheMiddleOfAMeetingStillOffersIt() {
        XCTAssertEqual(pick([event()], at: t0.addingTimeInterval(12 * 60)), "e")
    }

    func testOnceperEventAndNotWhenBusyOrOff() {
        let e = event()
        XCTAssertNil(pick([e], at: t0, handled: ["e"]), "cancelled or already recorded")
        XCTAssertNil(pick([e], at: t0, idle: false), "another recording runs")
        XCTAssertNil(pick([e], at: t0, enabled: false), "setting off")
    }

    func testSkipsDayLongBlocksAndPicksTheRunningOne() {
        let block = event("block", startOffset: -3600, minutes: 9 * 60)
        let later = event("later", startOffset: 600)
        let now = event("now", startOffset: -60)
        XCTAssertEqual(pick([block, later, now], at: t0), "now")
    }

    func testLinklessEventsNeedSomeoneElse() {
        XCTAssertNil(pick([event(link: nil)], at: t0), "a block just for the user")
        XCTAssertNil(pick([event(link: "https://docs.google.com/x")], at: t0), "a non-call link is not a call")
        XCTAssertEqual(pick([event(link: nil, attendees: ["Sara Yılmaz"])], at: t0), "e", "a face-to-face meeting")
        XCTAssertEqual(pick([event(attendees: [])], at: t0), "e", "a call link alone is enough")
        let solo = event("solo", startOffset: -60, link: nil)
        let meeting = event("meeting", link: nil, attendees: ["Mert"])
        XCTAssertEqual(pick([solo, meeting], at: t0), "meeting", "skips the solo block for the running meeting")
    }

    func testModeFollowsTheCallLink() {
        XCTAssertEqual(AutoRecordPolicy.mode(for: event(link: "https://acme.zoom.us/j/1")), .meeting)
        XCTAssertEqual(AutoRecordPolicy.mode(for: event(link: "https://teams.microsoft.com/l/x")), .meeting)
        XCTAssertEqual(AutoRecordPolicy.mode(for: event(link: nil)), .room)
        XCTAssertEqual(AutoRecordPolicy.mode(for: event(link: "https://docs.google.com/x")), .room)
    }

    // MARK: End

    private func session(_ mode: CaptureMode = .meeting) -> AutoRecordPolicy.Session {
        AutoRecordPolicy.Session(eventID: "e", mode: mode, eventEnd: t0.addingTimeInterval(30 * 60))
    }

    func testMeetingEndsThirtySecondsAfterTheCallLeavesTheMic() {
        var s = session().observing(micInUse: true, at: t0.addingTimeInterval(60))
        s = s.observing(micInUse: false, at: t0.addingTimeInterval(600))
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(629)), .keepRecording)
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(630)), .callEnded)
    }

    func testMicComingBackKeepsRecording() {
        var s = session().observing(micInUse: true, at: t0)
        s = s.observing(micInUse: false, at: t0.addingTimeInterval(100))
        s = s.observing(micInUse: true, at: t0.addingTimeInterval(115))
        XCTAssertNil(s.micReleasedAt)
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(200)), .keepRecording)
        // A second release starts the grace period again.
        s = s.observing(micInUse: false, at: t0.addingTimeInterval(300))
        XCTAssertEqual(s.micReleasedAt, t0.addingTimeInterval(300))
        s = s.observing(micInUse: false, at: t0.addingTimeInterval(320))
        XCTAssertEqual(s.micReleasedAt, t0.addingTimeInterval(300), "the first release time is kept")
    }

    func testNoCallOnTheMicYetIsNotAnEnd() {
        // The user joins late: until a call has used the mic, a free mic means nothing.
        let s = session().observing(micInUse: false, at: t0.addingTimeInterval(60))
        XCTAssertNil(s.micReleasedAt)
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(20 * 60)), .keepRecording)
    }

    func testEventEndPlusFifteenMinutesIsTheBackstop() {
        let s = session().observing(micInUse: true, at: t0)
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(45 * 60 - 1)), .keepRecording)
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(45 * 60)), .pastEventEnd)
    }

    func testRoomRecordingsOnlyEndOnTime() {
        var s = session(.room).observing(micInUse: true, at: t0)
        s = s.observing(micInUse: false, at: t0.addingTimeInterval(60))
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(10 * 60)), .keepRecording)
        XCTAssertEqual(AutoRecordPolicy.endDecision(s, now: t0.addingTimeInterval(45 * 60)), .pastEventEnd)
    }
}
