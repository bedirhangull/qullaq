//
//  Models.swift
//  Qullaq
//
//  Shared value types. Everything here is Codable so sessions persist as JSON.
//

import Foundation

// MARK: - Transcript

/// Who is speaking, inferred from the audio source: the microphone is "me",
/// system audio (the call) is "them".
enum TranscriptSource: String, Codable, Hashable, Sendable, CaseIterable {
    case me
    case them
}

struct TranscriptSegment: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var source: TranscriptSource
    /// Seconds since the session started.
    var start: TimeInterval
    var end: TimeInterval
    var text: String
}

/// `.meeting` = microphone + system audio (online call). `.room` = microphone only ("ortamı dinle").
enum CaptureMode: String, Codable, Hashable, Sendable {
    case meeting
    case room
}

// MARK: - Calendar

struct CalendarAttendee: Codable, Hashable, Sendable {
    var name: String
    var email: String?
}

struct CalendarEventInfo: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var title: String
    var start: Date
    var end: Date
    var attendees: [CalendarAttendee]
    var organizer: String?
    var meetingURL: String?
    var notes: String?
    var calendarName: String?

    /// "Sara", "Sara ve Mert", "Sara, Mert +2"
    var attendeeSummary: String {
        let names = attendees.map { $0.name.split(separator: " ").first.map(String.init) ?? $0.name }
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        case 2: return "\(names[0]) ve \(names[1])"
        default: return "\(names[0]), \(names[1]) +\(names.count - 2)"
        }
    }
}

// MARK: - Linear

struct LinearViewer: Codable, Hashable, Sendable {
    var id: String
    var name: String
    var email: String?
    var organizationName: String?
}

struct LinearTeam: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var key: String
    var name: String
}

/// A member of a Linear team, for assigning created issues.
struct LinearMember: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var displayName: String?
    var email: String?
    var active: Bool?
}

struct LinearLabel: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
}

/// Who and which labels a team's new issues can get.
struct LinearTeamDirectory: Hashable, Sendable {
    var teamId: String
    var members: [LinearMember]
    var labels: [LinearLabel]
}

struct LinearCreatedIssue: Hashable, Sendable {
    var id: String
    var identifier: String
    var url: String
}

struct LinearCreatedComment: Hashable, Sendable {
    var id: String
    var url: String?
}

struct LinearIssue: Codable, Hashable, Identifiable, Sendable {
    var id: String
    /// e.g. "HRP-684"
    var identifier: String
    var title: String
    var description: String?
    var url: String
    var stateName: String?
    var stateType: String?
    var priority: Int?
    var teamKey: String?
    var teamId: String?
    var projectName: String?
    var assigneeName: String?
    var labels: [String]
}

// MARK: - Analysis

struct ActionItem: Codable, Hashable, Sendable {
    var text: String
    var owner: String?
}

struct Quote: Codable, Hashable, Sendable {
    var speaker: String
    var text: String
    var timestamp: String?
}

enum Relevance: String, Codable, Hashable, Sendable {
    case high, medium, low
}

/// Meeting context Claude extracted for one Linear issue.
struct TaskContext: Codable, Hashable, Identifiable, Sendable {
    var id: String { issueIdentifier }
    var issueId: String
    var issueIdentifier: String
    var issueTitle: String
    var issueURL: String?
    var relevance: Relevance
    var summary: String
    var decisions: [String]
    var requirements: [String]
    var openQuestions: [String]
    var actionItems: [ActionItem]
    var quotes: [Quote]
    /// Set once the context was posted to Linear as a comment.
    var postedCommentURL: String?
}

/// Work discussed in the meeting that matches no existing issue.
struct TaskSuggestion: Codable, Hashable, Identifiable, Sendable {
    var id: UUID = UUID()
    var title: String
    var description: String
    var createdIssueIdentifier: String?
    var createdIssueURL: String?
}

/// Kinds of work a meeting produces; raw values are what Claude returns.
enum TaskCategory: String, Codable, Hashable, Sendable, CaseIterable {
    case bug
    case feature
    case research
    case followUp = "follow_up"
    case meeting
    case other

    /// Turkish label, also the Notion select option.
    var label: String {
        switch self {
        case .bug: return "Bug"
        case .feature: return "Feature"
        case .research: return "Araştırma"
        case .followUp: return "Takip"
        case .meeting: return "Toplantı"
        case .other: return "Diğer"
        }
    }
}

/// One task that came out of the whole conversation (not only Linear-related work).
struct MeetingTask: Codable, Hashable, Identifiable, Sendable {
    var id: String { title }
    var title: String
    var category: TaskCategory
    var owner: String?
    var quote: Quote?
    /// A candidate Linear issue this task belongs to, if any.
    var linearIssueIdentifier: String?
    var linearIssueURL: String?
    /// Set once the task has a page in the team's Notion database.
    var notionPageID: String?
    var notionPageURL: String?
    var notionSentAt: Date?
    /// Set once the task was sent to Linear (one explicit click), either as a new issue
    /// (`linearIssueID` + identifier + URL) or as a comment on the matched issue
    /// (`linearCommentID` + URL). A sent task is never sent again.
    var linearIssueID: String?
    var linearCreatedIssueIdentifier: String?
    var linearCreatedIssueURL: String?
    var linearCommentID: String?
    var linearCommentURL: String?
    var linearSentAt: Date?

    var isSentToLinear: Bool { linearIssueID != nil || linearCommentID != nil }
}

struct MeetingAnalysis: Codable, Hashable, Sendable {
    var summary: String
    var decisions: [String]
    var taskContexts: [TaskContext]
    var newTaskSuggestions: [TaskSuggestion]
    /// Categorized tasks from the whole meeting; nil for analyses made before v0.2.
    var tasks: [MeetingTask]?
    var generatedAt: Date
    /// "claude-code:claude-opus-5-5" or "api:claude-opus-5-5"
    var generatedBy: String
}

// MARK: - Cleanup

/// What the post-session correction pass did.
struct TranscriptCleanupInfo: Codable, Hashable, Sendable {
    var model: String
    var editedSegments: Int
    var rejectedEdits: Int
    var batches: Int
    var failedBatches: Int
    var finishedAt: Date
}

// MARK: - Session

enum SessionStatus: String, Codable, Hashable, Sendable {
    case recording
    case transcribing
    case analyzing
    case done
    case failed
}

struct MeetingSession: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var startedAt: Date
    var endedAt: Date?
    var mode: CaptureMode
    var calendarEvent: CalendarEventInfo?
    /// The transcript used everywhere: echo removed, time-ordered and (once cleaned) corrected.
    var segments: [TranscriptSegment] = []
    /// What Whisper produced, untouched; nil for sessions recorded before v0.2 or interrupted ones.
    /// Every field added after v0.1.0 is optional so older session files keep decoding.
    var rawSegments: [TranscriptSegment]?
    /// Set once the cleanup pass ran; nil means it has not (or every batch failed).
    var cleanup: TranscriptCleanupInfo?
    var analysis: MeetingAnalysis?
    /// Why the last Notion send failed; nil after a successful one.
    var notionError: String?
    var status: SessionStatus = .recording
    var errorMessage: String?
    /// Set when the session was found unfinished at launch (Qullaq quit or crashed mid-meeting).
    var interruptedAt: Date?
    #if DEBUG
    /// DEBUG test recording (qullaq://debug/record): never sent to Claude, Linear or Notion.
    var isTest: Bool?
    #endif

    var duration: TimeInterval {
        (endedAt ?? Date()).timeIntervalSince(startedAt)
    }

    /// The raw Whisper transcript when asked for and available, else the working transcript.
    func transcriptForDisplay(raw: Bool) -> [TranscriptSegment] {
        raw ? (rawSegments ?? segments) : segments
    }

    var wordCount: Int {
        segments.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
    }
}
