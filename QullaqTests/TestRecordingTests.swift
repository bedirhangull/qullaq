//
//  TestRecordingTests.swift
//  QullaqTests
//
//  DEBUG test recordings (qullaq://debug/record) must never reach Claude, Linear or Notion,
//  whatever ends them.
//

#if DEBUG
import XCTest
@testable import Qullaq

@MainActor
final class TestRecordingTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("qullaq-test-rec-\(UUID().uuidString)")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func testSession(status: SessionStatus, speech: Bool = true) -> MeetingSession {
        var session = MeetingSession(title: "Test", startedAt: Date(timeIntervalSince1970: 1_000), mode: .meeting, status: status)
        session.isTest = true
        if speech { session.segments = [TranscriptSegment(source: .them, start: 0, end: 3, text: "Üç D S hatasını tekrar ürettim")] }
        return session
    }

    /// "Bitir", the auto-record end (which calls stop) and "Yeniden analiz et" all go through
    /// MeetingRecorder.analyze, whose first check is this gate; Linear and Notion use it too.
    func testGateBlocksEveryIntegrationForTestSessions() {
        XCTAssertTrue(TestRecording.blocksIntegrations(testSession(status: .analyzing)))
        var real = testSession(status: .analyzing)
        real.isTest = nil
        XCTAssertFalse(TestRecording.blocksIntegrations(real))
        XCTAssertFalse(TestRecording.blocksIntegrations(nil))
    }

    func testClosedInsteadOfAnalyzed() {
        let closed = TestRecording.closed(testSession(status: .transcribing))
        XCTAssertEqual(closed.status, .done)
        XCTAssertEqual(closed.errorMessage, TestRecording.note)
        XCTAssertNil(closed.analysis)
        XCTAssertEqual(TestRecording.closed(testSession(status: .recording, speech: false)).status, .failed)
    }

    /// Quit or crash mid-recording, then launch: recovery closes it and never queues it.
    func testRecoveryNeverQueuesATestRecording() {
        for status in [SessionStatus.recording, .transcribing, .analyzing] {
            let (session, outcome) = InterruptedSessionRecovery.recover(testSession(status: status), now: Date())
            XCTAssertEqual(outcome, .test, "\(status)")
            XCTAssertEqual(session.status, .done)
            XCTAssertNotNil(session.interruptedAt)
        }

        let store = SessionStore(directory: directory)
        store.upsert(testSession(status: .recording))
        let reloaded = SessionStore(directory: directory)
        reloaded.load()
        XCTAssertEqual(reloaded.takeRecoveredForAnalysis(), [], "nothing for the pipeline")
        XCTAssertEqual(reloaded.sessions.first?.errorMessage, TestRecording.note)
    }

    func testFlagRoundTripsAndOldFilesHaveNone() throws {
        let store = SessionStore(directory: directory)
        store.upsert(testSession(status: .done))
        let reloaded = SessionStore(directory: directory)
        reloaded.load()
        XCTAssertEqual(reloaded.sessions.first?.isTest, true)

        try LegacySessionFixture.write(to: directory)
        let legacy = SessionStore(directory: directory)
        legacy.load()
        XCTAssertNil(legacy.session(LegacySessionFixture.id)?.isTest)
    }
}
#endif
