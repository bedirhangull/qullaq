//
//  MeetingWatcher.swift
//  Qullaq
//
//  "Meete girdim" detection: pops the notch when a calendar meeting starts or another
//  app (Zoom, Meet in Chrome, Teams…) starts using the microphone.
//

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

    /// How long the greeting stays before it closes itself.
    static let duration: TimeInterval = 20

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

    /// A calendar meeting or a known meeting app gets the warm greeting.
    var isWarm: Bool {
        switch trigger {
        case .calendar: return true
        case .microphone(let kind):
            if case .meeting = kind { return true }
            return false
        }
    }

    var headline: String {
        isWarm ? "Selam 👋 Toplantıdaysan dinlemeye başlayabilirim" : "Mikrofon açıldı, toplantıysa dinleyebilirim"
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

@MainActor
final class MeetingWatcher: ObservableObject {
    @Published private(set) var prompt: MeetingPrompt?

    private unowned let environment: AppEnvironment
    private var timer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var promptedEventIDs = Set<String>()
    private var lastMicPrompt: Date?
    private var dismissWork: DispatchWorkItem?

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
    }

    func dismiss() {
        dismissWork?.cancel()
        prompt = nil
    }

    /// The user accepted the prompt.
    func accept(mode: CaptureMode = .meeting) {
        let event = prompt?.event ?? environment.calendar.currentOrNextEvent
        dismiss()
        environment.recorder.start(mode: mode, event: event)
    }

    private var canPrompt: Bool {
        environment.settings.autoPromptOnMeeting && environment.recorder.phase == .idle && prompt == nil
    }

    private func tick() {
        environment.calendar.reload()
        guard canPrompt else { return }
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
}
