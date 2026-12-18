//
//  TestRecording.swift
//  Qullaq
//
//  DEBUG only. Recordings started with qullaq://debug/record are test recordings: whatever ends
//  them ("Bitir", the auto-record end, a quit followed by recovery, "Yeniden analiz et"), their
//  transcript never reaches Claude (cleanup, analysis), Linear (issue prefetch, comments, new
//  issues) or Notion. The session is marked `isTest` and closed as "done" with a note.
//  None of this exists in Release builds.
//

#if DEBUG
import Foundation

enum TestRecording {
    static let note = "Test kaydı: Claude, Linear ve Notion'a gönderilmedi."

    /// Whether integrations (Claude, Linear, Notion) must leave this session alone.
    static func blocksIntegrations(_ session: MeetingSession?) -> Bool {
        session?.isTest == true
    }

    /// How a test session is closed instead of running the pipeline.
    static func closed(_ session: MeetingSession) -> MeetingSession {
        var closed = session
        closed.status = closed.segments.isEmpty ? .failed : .done
        closed.errorMessage = note
        return closed
    }
}
#endif
