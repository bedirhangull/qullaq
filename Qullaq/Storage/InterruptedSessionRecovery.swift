//
//  InterruptedSessionRecovery.swift
//  Qullaq
//
//  A session file still "recording" / "transcribing" / "analyzing" at launch means Qullaq was
//  quit or crashed mid-meeting. The recorder autosaves its raw segments every 20 s, so up to the
//  last ~20 s are lost, and what is saved is unmerged (echo duplicates, two sources unsorted).
//  This decides, per session, how to close it; SessionStore applies it on load and the recorder
//  runs the sessions that need it through the normal pipeline (cleanup → analysis → Notion).
//

import Foundation

enum InterruptedSessionRecovery {
    static let note = "Kayıt yarıda kesildi (Qullaq kapandı); yakalanan metin korundu."
    static let emptyNote = "Kayıt yarıda kesildi; hiç konuşma yakalanmadı."

    enum Outcome: Equatable {
        /// Not interrupted; left as it is.
        case untouched
        /// No speech was saved: closed as failed ("konuşma yok").
        case empty
        /// Speech was saved: merged and waiting for the pipeline.
        case needsAnalysis
        /// The analysis was already stored before the stop: just marked done, never analyzed again.
        case alreadyAnalyzed
        #if DEBUG
        /// A DEBUG test recording: closed with its note, never queued for the pipeline.
        case test
        #endif
    }

    static func isInterrupted(_ session: MeetingSession) -> Bool {
        switch session.status {
        case .recording, .transcribing, .analyzing: return true
        case .done, .failed: return false
        }
    }

    static func recover(_ session: MeetingSession, now: Date) -> (session: MeetingSession, outcome: Outcome) {
        guard isInterrupted(session) else { return (session, .untouched) }
        #if DEBUG
        if TestRecording.blocksIntegrations(session) {
            var closed = TestRecording.closed(session)
            closed.interruptedAt = closed.interruptedAt ?? now
            closed.endedAt = closed.endedAt ?? closed.segments.map(\.end).max().map { closed.startedAt.addingTimeInterval($0) } ?? closed.startedAt
            return (closed, .test)
        }
        #endif
        var recovered = session
        recovered.interruptedAt = recovered.interruptedAt ?? now

        if recovered.segments.isEmpty {
            recovered.status = .failed
            recovered.errorMessage = emptyNote
            // Without an end the duration would keep growing with the clock.
            recovered.endedAt = recovered.endedAt ?? recovered.startedAt
            return (recovered, .empty)
        }

        recovered.endedAt = recovered.endedAt ?? recovered.segments.map(\.end).max().map { recovered.startedAt.addingTimeInterval($0) }
        if recovered.analysis != nil {
            recovered.status = .done
            recovered.errorMessage = recovered.errorMessage ?? note
            return (recovered, .alreadyAnalyzed)
        }
        // A stop that got as far as merging keeps both copies; an autosave has only the raw one.
        if recovered.rawSegments == nil {
            recovered.rawSegments = recovered.segments
            recovered.segments = TranscriptMerger.merge(recovered.segments)
        }
        recovered.status = .analyzing
        recovered.errorMessage = note
        return (recovered, .needsAnalysis)
    }

    /// The message a recovered session shows after its analysis, keeping the "yarıda kesildi" note.
    static func message(interrupted: Bool, analysisNote: String?) -> String? {
        let parts = [interrupted ? note : nil, analysisNote].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}
