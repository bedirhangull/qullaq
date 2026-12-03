//
//  MeetingWatcher.swift
//  Qullaq
//
//  "Meete girdim" detection: pops the notch when a calendar meeting starts or another
//  app (Zoom, Meet in Chrome, Teams…) starts using the microphone.
//

import Combine
import Foundation

struct MeetingPrompt: Equatable, Identifiable {
    enum Trigger: Equatable {
        case calendar
        case microphone([String])
    }
    let id = UUID()
    let trigger: Trigger
    let event: CalendarEventInfo?

    /// "Sara ile 'Sprint planning' başlıyor" / "Google Chrome mikrofonu kullanıyor"
    var headline: String {
        switch trigger {
        case .calendar:
            if let event {
                let who = event.attendeeSummary
                return who.isEmpty ? "\(event.title) başlıyor" : "\(who) ile \(event.title)"
            }
            return "Toplantı başlıyor"
        case .microphone(let apps):
            if let event { return "\(event.title) — toplantıya girdin mi?" }
            if let app = apps.first { return "\(app) mikrofonu kullanıyor" }
            return "Mikrofon kullanımda"
        }
    }

    var detail: String {
        switch trigger {
        case .calendar: return "Dinlemeye başlayayım mı? Bitince Linear görevlerinle eşleştiririm."
        case .microphone: return "Toplantıdaysan dinlemeye başlayayım mı?"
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
        show(MeetingPrompt(trigger: .microphone(environment.micActivity.activeInputAppNames), event: environment.calendar.currentOrNextEvent))
    }

    private func show(_ newPrompt: MeetingPrompt) {
        prompt = newPrompt
        NotchRouter.shared.open(.home, reason: .notification)
        NotchRouter.shared.bounce()

        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.prompt?.id == newPrompt.id else { return }
            self.prompt = nil
            if self.environment.recorder.phase == .idle {
                NotchRouter.shared.close()
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 45, execute: work)
    }
}
