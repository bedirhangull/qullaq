//
//  SessionStoreTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

@MainActor
final class SessionStoreTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("qullaq-tests-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testUpsertPersistsAndReloadsNewestFirst() {
        let store = SessionStore(directory: directory)
        let older = MeetingSession(title: "Eski", startedAt: Date(timeIntervalSince1970: 1_000), mode: .room, status: .done)
        let newer = MeetingSession(title: "Yeni", startedAt: Date(timeIntervalSince1970: 2_000), mode: .meeting, status: .done)
        store.upsert(older)
        store.upsert(newer)

        let reloaded = SessionStore(directory: directory)
        reloaded.load()
        XCTAssertEqual(reloaded.sessions.map(\.title), ["Yeni", "Eski"])
    }

    func testInterruptedRecordingIsRecoveredOnLoad() {
        let store = SessionStore(directory: directory)
        var session = MeetingSession(title: "Yarım", startedAt: Date(), mode: .meeting, status: .recording)
        session.segments = [TranscriptSegment(source: .me, start: 0, end: 3, text: "Merhaba")]
        store.upsert(session)

        let reloaded = SessionStore(directory: directory)
        reloaded.load()
        XCTAssertEqual(reloaded.session(session.id)?.status, .done)
        XCTAssertNotNil(reloaded.session(session.id)?.errorMessage)
    }

    // MARK: - Backward compatibility

    func testV010SessionFileStillLoads() throws {
        try LegacySessionFixture.write(to: directory)
        let store = SessionStore(directory: directory)
        store.load()
        let session = try XCTUnwrap(store.session(LegacySessionFixture.id), "an old file must not be dropped")
        XCTAssertEqual(session.segments.count, 2)
        XCTAssertNil(session.rawSegments)
        XCTAssertEqual(session.analysis?.taskContexts.first?.postedCommentURL, "https://linear.app/x/issue/HRP-684#comment-1")
    }

    func testRawSegmentsRoundTrip() {
        let store = SessionStore(directory: directory)
        var session = MeetingSession(title: "Ham", startedAt: Date(), mode: .meeting, status: .done)
        let raw = [TranscriptSegment(source: .me, start: 0, end: 2, text: "ham metin")]
        session.rawSegments = raw
        session.segments = [TranscriptSegment(source: .me, start: 0, end: 2, text: "Ham metin.")]
        store.upsert(session)

        let reloaded = SessionStore(directory: directory)
        reloaded.load()
        XCTAssertEqual(reloaded.session(session.id)?.rawSegments, raw)
        XCTAssertEqual(reloaded.session(session.id)?.transcriptForDisplay(raw: true), raw)
    }

    func testDeleteRemovesFile() {
        let store = SessionStore(directory: directory)
        let session = MeetingSession(title: "Sil", startedAt: Date(), mode: .room, status: .done)
        store.upsert(session)
        store.delete(session.id)

        let reloaded = SessionStore(directory: directory)
        reloaded.load()
        XCTAssertTrue(reloaded.sessions.isEmpty)
    }

    func testAttendeeSummary() {
        func event(_ names: [String]) -> CalendarEventInfo {
            CalendarEventInfo(id: "1", title: "Sync", start: Date(), end: Date(), attendees: names.map { CalendarAttendee(name: $0) })
        }
        XCTAssertEqual(event([]).attendeeSummary, "")
        XCTAssertEqual(event(["Sara Yılmaz"]).attendeeSummary, "Sara")
        XCTAssertEqual(event(["Sara Yılmaz", "Mert Kaya"]).attendeeSummary, "Sara ve Mert")
        XCTAssertEqual(event(["Sara", "Mert", "Ece", "Can"]).attendeeSummary, "Sara, Mert +2")
    }
}
