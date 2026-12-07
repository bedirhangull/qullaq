//
//  MeetingWatcher.swift
//  Qullaq
//
//  "Meete girdim" detection: pops the notch when a calendar meeting starts or another
//  app (Zoom, Meet in Chrome, Teams…) starts using the microphone.
//

import AppKit
import Combine
import Foundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "MeetingWatcher")

struct MeetingPrompt: Equatable, Identifiable {
    enum Trigger: Equatable {
        case calendar
        /// Another app opened the microphone; `kind` says whether it looks like a meeting.
        case microphone(MeetingApps.Kind)
    }

    /// How long the meeting stays "detected" (logo on the closed notch's right wing).
    static let duration: TimeInterval = 20
    /// The welcome card closes itself after this (the spec's 8 s countdown); the detected state
    /// stays until `duration`.
    static let cardDuration: TimeInterval = QTokens.Motion.welcomeCountdown

    let id = UUID()
    let trigger: Trigger
    let event: CalendarEventInfo?
    let shownAt: Date

    init(trigger: Trigger, event: CalendarEventInfo?, shownAt: Date = Date()) {
        self.trigger = trigger
        self.event = event
        self.shownAt = shownAt
    }

    var expiresAt: Date { shownAt.addingTimeInterval(Self.duration) }
    var cardClosesAt: Date { shownAt.addingTimeInterval(Self.cardDuration) }

    /// A calendar meeting or a known meeting app gets the warm greeting.
    var isWarm: Bool {
        switch trigger {
        case .calendar: return true
        case .microphone(let kind):
            if case .meeting = kind { return true }
            return false
        }
    }

    /// The welcome card's title and line under it.
    var title: String { isWarm ? "Selam 👋" : "Mikrofon açıldı" }
    var subtitle: String { isWarm ? "Toplantıdaysan dinlemeye başlayabilirim." : "Toplantıysa dinleyebilirim." }

    /// One line for compact places (home's prompt card), worded as before the welcome card split it.
    var headline: String {
        isWarm ? "Selam 👋 Toplantıdaysan dinlemeye başlayabilirim" : "Mikrofon açıldı, toplantıysa dinleyebilirim"
    }

    /// "14:00–14:45 · Google Meet": the event's time and where it happens.
    static func eventLine(_ event: CalendarEventInfo, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "tr_TR")
        formatter.timeZone = timeZone
        formatter.dateFormat = "HH:mm"
        let time = "\(formatter.string(from: event.start))–\(formatter.string(from: event.end))"
        guard let platform = platform(of: event.meetingURL) else { return time }
        return "\(time) · \(platform)"
    }

    /// The call service behind a meeting link, if it is a known one.
    static func platform(of link: String?) -> String? {
        guard let link = link?.lowercased() else { return nil }
        if link.contains("meet.google.com") { return "Google Meet" }
        if link.contains("zoom.us") { return "Zoom" }
        if link.contains("teams.microsoft.com") || link.contains("teams.live.com") { return "Microsoft Teams" }
        if link.contains("webex.com") { return "Webex" }
        return nil
    }

    /// "Sara ile Sprint planning" / "Zoom mikrofonu kullanıyor"
    var detail: String {
        if let event {
            let who = event.attendeeSummary
            return who.isEmpty ? event.title : "\(who) ile \(event.title)"
        }
        switch trigger {
        case .calendar: return "Takvimindeki toplantı başlıyor"
        case .microphone(.meeting(let app)), .microphone(.other(let app)): return "\(app) mikrofonu kullanıyor"
        case .microphone(.unknown): return "Bir uygulama mikrofonu kullanıyor"
        }
    }
}

/// A calendar meeting about to be recorded on its own ("5 sn içinde dinlemeye başlıyorum").
struct AutoStartCountdown: Equatable, Identifiable {
    let id = UUID()
    let event: CalendarEventInfo
    let mode: CaptureMode
    let startsAt: Date
}

@MainActor
final class MeetingWatcher: ObservableObject {
    @Published private(set) var prompt: MeetingPrompt?
    /// The auto-record countdown on screen, if any.
    @Published private(set) var autoStart: AutoStartCountdown?

    private unowned let environment: AppEnvironment
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var promptedEventIDs = Set<String>()
    private var lastMicPrompt: Date?
    private var dismissWork: DispatchWorkItem?
    private var cardWork: DispatchWorkItem?
    // Auto-record: events already counted down for (started or cancelled), the countdown's timer,
    // and the recording it started, followed until the call leaves the mic.
    private var autoHandledEventIDs = Set<String>()
    private var autoStartWork: DispatchWorkItem?
    private var autoSession: AutoRecordPolicy.Session?
    private var autoTimer: Timer?
    #if DEBUG
    /// Events added with qullaq://debug/autorecord, checked like calendar events.
    private var debugEvents: [CalendarEventInfo] = []
    #endif

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    func start() {
        environment.micActivity.start()
        environment.micActivity.$isMicInUseByOtherApp
            .removeDuplicates()
            .sink { [weak self] inUse in
                if inUse { self?.micStarted() }
            }
            .store(in: &cancellables)

        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        tick()

        autoTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.autoTick() }
        }
        // Waking in the middle of a meeting should offer it right away, not on the next tick.
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.environment.calendar.reload()
                self?.autoTick()
            }
            .store(in: &cancellables)
    }

    func dismiss() {
        dismissWork?.cancel()
        cardWork?.cancel()
        prompt = nil
    }

    /// The user accepted the prompt.
    func accept(mode: CaptureMode = .meeting) {
        let event = prompt?.event ?? environment.calendar.currentOrNextEvent
        dismiss()
        environment.recorder.start(mode: mode, event: event)
    }

    private var canPrompt: Bool {
        environment.settings.autoPromptOnMeeting && environment.recorder.phase == .idle && prompt == nil && autoStart == nil
    }

    private func tick() {
        environment.calendar.reload()
        // With auto-record on, a starting calendar meeting gets the countdown instead of the greeting.
        guard canPrompt, !environment.settings.autoRecordCalendarMeetings else { return }
        let now = Date()
        guard let event = environment.calendar.upcoming.first(where: {
            !promptedEventIDs.contains($0.id) && abs($0.start.timeIntervalSince(now)) <= 90
        }) else { return }
        promptedEventIDs.insert(event.id)
        show(MeetingPrompt(trigger: .calendar, event: event))
    }

    private func micStarted() {
        guard canPrompt else { return }
        if let last = lastMicPrompt, Date().timeIntervalSince(last) < 10 * 60 { return }
        lastMicPrompt = Date()
        let apps = environment.micActivity.activeInputApps
        let event = environment.calendar.currentOrNextEvent
        let kind = MeetingApps.classify(apps, meetOpenInBrowser: Self.meetEvidence(apps: apps, event: event))
        show(MeetingPrompt(trigger: .microphone(kind), event: event))
    }

    /// A browser on the mic counts as a Google Meet call when the calendar meeting links to Meet
    /// or a browser window is titled like a Meet tab (titles need Screen Recording permission).
    private static func meetEvidence(apps: [InputApp], event: CalendarEventInfo?) -> Bool {
        guard apps.contains(where: MeetingApps.isBrowser) else { return false }
        if MeetingApps.isGoogleMeetLink(event?.meetingURL) { return true }
        return MeetingApps.browserWindowTitles().contains(where: MeetingApps.looksLikeMeetTitle)
    }

    private func show(_ newPrompt: MeetingPrompt) {
        logger.info("Greeting (\(newPrompt.isWarm ? "warm" : "soft", privacy: .public)): \(newPrompt.detail, privacy: .public)")
        prompt = newPrompt
        NotchRouter.shared.open(.greeting, reason: .notification)
        NotchRouter.shared.bounce()

        // The card folds after its countdown; the notch keeps the detected logo until `duration`.
        cardWork?.cancel()
        let card = DispatchWorkItem { [weak self] in
            guard let self, self.prompt?.id == newPrompt.id else { return }
            NotchRouter.shared.close(ifShowing: .greeting)
        }
        cardWork = card
        DispatchQueue.main.asyncAfter(deadline: .now() + MeetingPrompt.cardDuration, execute: card)

        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.prompt?.id == newPrompt.id else { return }
            self.prompt = nil
            if self.environment.recorder.phase == .idle {
                NotchRouter.shared.close(ifShowing: .greeting)
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + MeetingPrompt.duration, execute: work)
    }

    // MARK: - Auto-record

    /// Every 5 s: follow an auto-started recording to its end, or start a countdown for a
    /// calendar meeting that is running.
    private func autoTick(now: Date = Date()) {
        let recorder = environment.recorder
        if let session = autoSession {
            switch recorder.phase {
            case .preparing:
                return
            case .recording:
                let updated = session.observing(micInUse: environment.micActivity.isMicInUseByOtherApp, at: now)
                autoSession = updated
                let decision = AutoRecordPolicy.endDecision(updated, now: now)
                guard decision != .keepRecording else { return }
                logger.info("Auto-record: ending (\(String(describing: decision), privacy: .public))")
                autoSession = nil
                recorder.stop(trigger: .autoRecord(String(describing: decision)))
            default:
                // Stopped by hand ("Bitir") or failed.
                autoSession = nil
            }
            return
        }
        guard autoStart == nil else { return }
        var events = environment.calendar.upcoming
        #if DEBUG
        events += debugEvents
        #endif
        guard let event = AutoRecordPolicy.eventToStart(
            events,
            now: now,
            handled: autoHandledEventIDs,
            enabled: environment.settings.autoRecordCalendarMeetings,
            recorderIdle: !recorder.isBusy
        ) else { return }
        beginCountdown(for: event, now: now)
    }

    private func beginCountdown(for event: CalendarEventInfo, now: Date) {
        autoHandledEventIDs.insert(event.id)
        // The calendar wins over a microphone greeting that happens to be up.
        if prompt != nil {
            dismiss()
            NotchRouter.shared.close(ifShowing: .greeting)
        }
        let countdown = AutoStartCountdown(event: event, mode: AutoRecordPolicy.mode(for: event),
                                           startsAt: now.addingTimeInterval(AutoRecordPolicy.countdown))
        logger.info("Auto-record: countdown for \(event.title, privacy: .public) (\(countdown.mode.rawValue, privacy: .public))")
        autoStart = countdown
        NotchRouter.shared.open(.autoStart, reason: .notification)
        NotchRouter.shared.bounce()

        autoStartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.autoStart?.id == countdown.id else { return }
            self.startAutoRecording()
        }
        autoStartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + AutoRecordPolicy.countdown, execute: work)
    }

    /// "Şimdi başla", or the countdown ran out.
    func startAutoRecording() {
        autoStartWork?.cancel()
        guard let countdown = autoStart else { return }
        autoStart = nil
        guard !environment.recorder.isBusy else { return }
        logger.info("Auto-record: recording \(countdown.event.title, privacy: .public)")
        environment.recorder.start(mode: countdown.mode, event: countdown.event)
        autoSession = AutoRecordPolicy.Session(eventID: countdown.event.id, mode: countdown.mode, eventEnd: countdown.event.end)
    }

    /// "İptal": this event is not offered again.
    func cancelAutoRecording() {
        autoStartWork?.cancel()
        guard let countdown = autoStart else { return }
        logger.info("Auto-record: cancelled for \(countdown.event.title, privacy: .public)")
        autoStart = nil
        NotchRouter.shared.close(ifShowing: .autoStart)
    }

    #if DEBUG
    /// DEBUG: shows a welcome card for the spec's sample meeting (qullaq://debug/greeting).
    func debugShowSample(warm: Bool) {
        let start = Calendar.current.date(bySettingHour: 14, minute: 0, second: 0, of: Date()) ?? Date()
        let event = CalendarEventInfo(
            id: "debug-sample", title: "Sprint planlama", start: start, end: start.addingTimeInterval(45 * 60),
            attendees: [CalendarAttendee(name: "Sara Yılmaz", email: nil), CalendarAttendee(name: "Bedirhan Kaya", email: nil)],
            meetingURL: "https://meet.google.com/abc-defg-hij"
        )
        show(MeetingPrompt(trigger: warm ? .calendar : .microphone(.other("Sesli Notlar")), event: warm ? event : nil))
    }

    /// DEBUG: a calendar event with a call link starting in `seconds` (qullaq://debug/autorecord).
    func debugAddEvent(startingIn seconds: TimeInterval, minutes: Double, withLink: Bool) {
        let start = Date().addingTimeInterval(seconds)
        let event = CalendarEventInfo(
            id: "debug-auto-\(UUID().uuidString)", title: "Test toplantısı", start: start,
            end: start.addingTimeInterval(minutes * 60),
            // A linkless test event needs someone besides the user to count as a meeting.
            attendees: withLink ? [] : [CalendarAttendee(name: "Sara Yılmaz", email: nil)],
            meetingURL: withLink ? "https://meet.google.com/abc-defg-hij" : nil
        )
        debugEvents.append(event)
        logger.info("Auto-record (DEBUG): event in \(Int(seconds)) s for \(Int(minutes)) min, link: \(withLink)")
    }
    #endif
}
