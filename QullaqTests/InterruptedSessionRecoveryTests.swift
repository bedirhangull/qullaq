//
//  InterruptedSessionRecoveryTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

final class InterruptedSessionRecoveryTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private let now = Date(timeIntervalSince1970: 1_000_900)

    /// A session file as an autosave leaves it when Qullaq is killed mid-meeting: raw segments,
    /// "Karşı taraf" echoed on the mic, sources out of order.
    private func stuckRecording() -> MeetingSession {
        var session = MeetingSession(title: "Sprint", startedAt: start, mode: .meeting, status: .recording)
        session.segments = [
            TranscriptSegment(source: .them, start: 4, end: 7, text: "3DS hatasını Safari'de ürettim"),
            TranscriptSegment(source: .me, start: 0, end: 3, text: "Başlayalım"),
            TranscriptSegment(source: .me, start: 4.5, end: 7.2, text: "3DS hatasını Safari'de ürettim"),
        ]
        return session
    }

    func testFinishedSessionsAreUntouched() {
        var done = stuckRecording()
        done.status = .done
        XCTAssertEqual(InterruptedSessionRecovery.recover(done, now: now).outcome, .untouched)
        done.status = .failed
        XCTAssertEqual(InterruptedSessionRecovery.recover(done, now: now).outcome, .untouched)
    }

    func testRecordingWithSpeechIsMergedAndQueued() {
        let (session, outcome) = InterruptedSessionRecovery.recover(stuckRecording(), now: now)
        XCTAssertEqual(outcome, .needsAnalysis)
        XCTAssertEqual(session.status, .analyzing)
        XCTAssertEqual(session.errorMessage, InterruptedSessionRecovery.note)
        XCTAssertEqual(session.interruptedAt, now)
        XCTAssertEqual(session.rawSegments?.count, 3, "the autosaved text is kept as the raw transcript")
        XCTAssertEqual(session.segments.map(\.text), ["Başlayalım", "3DS hatasını Safari'de ürettim"], "echo dropped, time order")
        XCTAssertEqual(session.endedAt, start.addingTimeInterval(7.2))
    }

    func testRecordingWithoutSpeechIsClosedAsEmpty() {
        var stuck = stuckRecording()
        stuck.segments = []
        let (session, outcome) = InterruptedSessionRecovery.recover(stuck, now: now)
        XCTAssertEqual(outcome, .empty)
        XCTAssertEqual(session.status, .failed)
        XCTAssertEqual(session.errorMessage, InterruptedSessionRecovery.emptyNote)
        XCTAssertEqual(session.endedAt, start)
    }

    func testStopThatAlreadyMergedIsNotMergedAgain() {
        var stuck = stuckRecording()
        stuck.status = .analyzing
        stuck.rawSegments = stuck.segments
        stuck.segments = [TranscriptSegment(source: .me, start: 0, end: 3, text: "Düzeltilmiş metin")]
        let (session, outcome) = InterruptedSessionRecovery.recover(stuck, now: now)
        XCTAssertEqual(outcome, .needsAnalysis)
        XCTAssertEqual(session.segments.map(\.text), ["Düzeltilmiş metin"], "cleaned text is reused, not replaced")
        XCTAssertEqual(session.rawSegments?.count, 3)
    }

    func testStoredAnalysisIsNeverRunAgain() {
        var stuck = stuckRecording()
        stuck.status = .analyzing
        stuck.analysis = MeetingAnalysis(summary: "Özet", decisions: [], taskContexts: [], newTaskSuggestions: [], generatedAt: now, generatedBy: "x")
        let (session, outcome) = InterruptedSessionRecovery.recover(stuck, now: now)
        XCTAssertEqual(outcome, .alreadyAnalyzed)
        XCTAssertEqual(session.status, .done)
    }

    func testRecoveredNoteSurvivesTheAnalysis() {
        XCTAssertEqual(InterruptedSessionRecovery.message(interrupted: true, analysisNote: nil), InterruptedSessionRecovery.note)
        XCTAssertEqual(InterruptedSessionRecovery.message(interrupted: true, analysisNote: "Linear bağlı değil."),
                       "\(InterruptedSessionRecovery.note) Linear bağlı değil.")
        XCTAssertNil(InterruptedSessionRecovery.message(interrupted: false, analysisNote: nil))
        XCTAssertEqual(InterruptedSessionRecovery.message(interrupted: false, analysisNote: "x"), "x")
    }
}
