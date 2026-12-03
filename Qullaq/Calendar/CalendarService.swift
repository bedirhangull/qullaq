//
//  CalendarService.swift
//  Qullaq
//
//  Reads meetings from the macOS Calendar database (which syncs Google/iCloud/Exchange
//  accounts added in System Settings). Read-only.
//

import AppKit
import EventKit
import Foundation

@MainActor
final class CalendarService: ObservableObject {
    @Published private(set) var authorization: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)
    /// Events from two hours ago until the end of tomorrow, sorted by start.
    @Published private(set) var upcoming: [CalendarEventInfo] = []

    private let store = EKEventStore()
    private var changeObserver: Any?

    var isAuthorized: Bool { authorization == .fullAccess }

    init() {
        changeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.reload() }
        }
    }

    func refreshAuthorization() {
        authorization = EKEventStore.authorizationStatus(for: .event)
        if isAuthorized { reload() }
    }

    func requestAccess() async {
        do {
            _ = try await store.requestFullAccessToEvents()
        } catch {
            // Status below tells the UI what happened.
        }
        refreshAuthorization()
        if authorization == .denied {
            openPrivacySettings()
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func reload() {
        guard isAuthorized else {
            upcoming = []
            return
        }
        let now = Date()
        let start = now.addingTimeInterval(-2 * 3600)
        let end = Calendar.current.startOfDay(for: now).addingTimeInterval(2 * 86400)
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        upcoming = store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.status != .canceled }
            .sorted { $0.startDate < $1.startDate }
            .map(Self.info(from:))
    }

    /// The meeting happening now (from 5 minutes before its start until its end), or the next
    /// one starting within 15 minutes.
    var currentOrNextEvent: CalendarEventInfo? {
        let now = Date()
        if let ongoing = upcoming.last(where: { $0.start.addingTimeInterval(-5 * 60) <= now && now < $0.end }) {
            return ongoing
        }
        return upcoming.first { $0.start > now && $0.start.timeIntervalSince(now) <= 15 * 60 }
    }

    var nextEvents: [CalendarEventInfo] {
        let now = Date()
        return upcoming.filter { $0.end > now }
    }

    // MARK: - Mapping

    private static let meetingURLPattern = try! NSRegularExpression(
        pattern: #"https://(?:meet\.google\.com|[\w.-]*zoom\.us|teams\.microsoft\.com|teams\.live\.com|[\w.-]*webex\.com|whereby\.com|app\.around\.co)/[^\s<>"')]+"#,
        options: [.caseInsensitive]
    )

    static func info(from event: EKEvent) -> CalendarEventInfo {
        let attendees: [CalendarAttendee] = (event.attendees ?? [])
            .filter { !$0.isCurrentUser && $0.participantType != .room && $0.participantType != .resource }
            .map { participant in
                let email = participant.url.absoluteString.hasPrefix("mailto:")
                    ? String(participant.url.absoluteString.dropFirst("mailto:".count))
                    : nil
                let name = participant.name?.trimmingCharacters(in: .whitespaces).nilIfEmpty
                    ?? email?.components(separatedBy: "@").first
                    ?? "Katılımcı"
                return CalendarAttendee(name: name, email: email)
            }

        return CalendarEventInfo(
            id: event.calendarItemExternalIdentifier ?? event.eventIdentifier ?? UUID().uuidString,
            title: event.title?.nilIfEmpty ?? "Toplantı",
            start: event.startDate,
            end: event.endDate,
            attendees: attendees,
            organizer: event.organizer?.name,
            meetingURL: meetingURL(in: event),
            notes: event.notes.map { String($0.prefix(2000)) },
            calendarName: event.calendar?.title
        )
    }

    private static func meetingURL(in event: EKEvent) -> String? {
        if let url = event.url?.absoluteString, matchesMeeting(url) { return url }
        for text in [event.location, event.notes].compactMap({ $0 }) {
            let range = NSRange(text.startIndex..., in: text)
            if let match = meetingURLPattern.firstMatch(in: text, range: range),
               let swiftRange = Range(match.range, in: text) {
                return String(text[swiftRange])
            }
        }
        return nil
    }

    private static func matchesMeeting(_ text: String) -> Bool {
        meetingURLPattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}

extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : self
    }
}
