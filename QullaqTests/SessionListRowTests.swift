//
//  SessionListRowTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class SessionListRowTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    private func session(title: String = "Sprint planlama", mode: CaptureMode = .meeting, minutes: Double = 42,
                         status: SessionStatus = .done, attendees: [String] = []) -> MeetingSession {
        var session = MeetingSession(title: title, startedAt: start, endedAt: start.addingTimeInterval(minutes * 60), mode: mode)
        session.status = status
        if !attendees.isEmpty {
            session.calendarEvent = CalendarEventInfo(id: "e", title: title, start: start, end: start,
                                                      attendees: attendees.map { CalendarAttendee(name: $0, email: nil) })
        }
        return session
    }

    func testMeta() {
        XCTAssertEqual(SessionListRow.meta(session(attendees: ["Sara Yılmaz", "Mert Can"])), "Sara ve Mert · 42 dk")
        XCTAssertEqual(SessionListRow.meta(session(title: "Haftalık 1:1")), "Toplantı · 42 dk")
        XCTAssertEqual(SessionListRow.meta(session(title: "Ortam kaydı", mode: .room, minutes: 1)), "1 dk", "no repeat of the title")
    }

    func testStatus() {
        XCTAssertEqual(SessionListRow.Status.of(session(status: .recording)), .init(text: "Kayıtta", kind: .live))
        XCTAssertEqual(SessionListRow.Status.of(session(status: .analyzing)), .init(text: "İşleniyor", kind: .live))
        XCTAssertEqual(SessionListRow.Status.of(session(status: .failed)), .init(text: "Hata", kind: .error))
        XCTAssertEqual(SessionListRow.Status.of(session()), .init(text: "Not", kind: .muted))
        var unsent = session()
        unsent.notionError = "401"
        XCTAssertEqual(SessionListRow.Status.of(unsent), .init(text: "Gönderilemedi", kind: .error))
    }

    func testTimeLabel() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let date = Date(timeIntervalSince1970: 14 * 3600 + 2 * 60)
        XCTAssertEqual(SessionListRow.timeLabel(date, now: date.addingTimeInterval(3600), calendar: calendar), "14:02")
        XCTAssertEqual(SessionListRow.timeLabel(date, now: date.addingTimeInterval(86_400 * 2), calendar: calendar), "01.01")
    }
}
