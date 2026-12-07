//
//  AutoRecordPolicy.swift
//  Qullaq
//
//  When a calendar meeting starts, Qullaq counts down and records it on its own. This is the
//  decision logic only, with the clock passed in: which event to start, in which mode, and when
//  an automatically started recording ends. MeetingWatcher drives it.
//

import Foundation

enum AutoRecordPolicy {
    /// Seconds the "dinlemeye başlıyorum" card counts down before recording starts.
    static let countdown: TimeInterval = 5
    /// A meeting app has to leave the mic for this long before the recording ends (it may come back).
    static let micReleaseGrace: TimeInterval = 30
    /// The recording ends at the latest this long after the event's end time.
    static let overrun: TimeInterval = 15 * 60
    /// Longer events are blocks of time, not meetings (all-day events never reach here).
    static let maxEventLength: TimeInterval = 8 * 60 * 60

    // MARK: Start

    /// The event to count down for now, if any: one that is running (so waking the Mac in the
    /// middle of a meeting still offers it), not handled before, not a day-long block, and a
    /// meeting: it links to a call, or at least one other person is invited (attendees exclude
    /// the user, rooms and resources). Linkless events just for the user are blocks of time.
    static func eventToStart(
        _ events: [CalendarEventInfo],
        now: Date,
        handled: Set<String>,
        enabled: Bool,
        recorderIdle: Bool
    ) -> CalendarEventInfo? {
        guard enabled, recorderIdle else { return nil }
        return events.first { event in
            !handled.contains(event.id)
                && event.start <= now && now < event.end
                && event.end.timeIntervalSince(event.start) <= maxEventLength
                && isMeeting(event)
        }
    }

    /// A call link, or (for a room recording) someone besides the user.
    static func isMeeting(_ event: CalendarEventInfo) -> Bool {
        MeetingPrompt.platform(of: event.meetingURL) != nil || !event.attendees.isEmpty
    }

    /// Meeting (mic + system audio) when the event links to a call service, else room (mic only).
    static func mode(for event: CalendarEventInfo) -> CaptureMode {
        MeetingPrompt.platform(of: event.meetingURL) != nil ? .meeting : .room
    }

    // MARK: End

    /// What the watcher knows about an automatically started recording.
    struct Session: Equatable {
        let eventID: String
        let mode: CaptureMode
        let eventEnd: Date
        /// Another app (the call) has used the mic since the recording started.
        var sawMicInUse = false
        /// When that app left the mic; nil while it has it (or never had it).
        var micReleasedAt: Date?

        /// Feeds the current mic state in; returns the updated session.
        func observing(micInUse: Bool, at now: Date) -> Session {
            var next = self
            if micInUse {
                next.sawMicInUse = true
                next.micReleasedAt = nil
            } else if sawMicInUse, micReleasedAt == nil {
                next.micReleasedAt = now
            }
            return next
        }
    }

    enum EndDecision: Equatable {
        case keepRecording
        /// The call left the mic `micReleaseGrace` seconds ago.
        case callEnded
        /// `overrun` past the event's end.
        case pastEventEnd
    }

    static func endDecision(_ session: Session, now: Date) -> EndDecision {
        if now >= session.eventEnd.addingTimeInterval(overrun) { return .pastEventEnd }
        // Room recordings have no call on the mic to follow; only the time limit ends them.
        if session.mode == .meeting, let released = session.micReleasedAt,
           now.timeIntervalSince(released) >= micReleaseGrace {
            return .callEnded
        }
        return .keepRecording
    }
}
