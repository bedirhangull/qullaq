//
//  MeetingRecorder.swift
//  Qullaq
//
//  The session pipeline from the sketch:
//  listen (mic + system audio) → local Whisper → text → session ends →
//  chunk the transcript → relate it to Linear tasks with Claude.
//

import AppKit
import AVFoundation
import Combine
import Foundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "Recorder")

@MainActor
final class MeetingRecorder: ObservableObject {
    enum Phase: Equatable {
        case idle
        case preparing(String)
        case recording
        case finishing(String)
        case analyzing(String)
        case failed(String)
    }

    @Published private(set) var phase: Phase = .idle
    /// The post-meeting pipeline's step and counters while finishing / analyzing; nil otherwise.
    @Published private(set) var pipeline: PipelineProgress?
    @Published private(set) var currentSessionID: UUID?
    @Published private(set) var transcriber: LiveTranscriber?
    /// Finished session the user has not opened yet (drives the ✓ in the closed notch).
    @Published var unseenSessionID: UUID?
    /// Per-context action in flight, keyed by issue identifier or suggestion id.
    @Published private(set) var busyActions = Set<String>()
    @Published var actionError: String?
    /// Linear send state of tasks being sent or that failed, by `linearTaskKey`. Sent tasks are
    /// stored on the task itself (`MeetingTask.isSentToLinear`).
    @Published private(set) var linearTaskStates: [String: LinearTaskSendState] = [:]

    private unowned let environment: AppEnvironment
    private var autosaveTimer: Timer?
    private var transcriberCancellable: AnyCancellable?
    private var prefetchedIssues: [LinearIssue]?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    var isRecording: Bool { phase == .recording }

    #if DEBUG
    /// Set by `debugRecord`; the next session created is a test recording.
    private var nextRecordingIsTest = false
    private var startsTestRecording: Bool { nextRecordingIsTest }
    #else
    private var startsTestRecording: Bool { false }
    #endif

    /// While a recording starts or runs, the notch panel takes no keyboard focus or keys.
    var blocksPanelKeyboard: Bool {
        switch phase {
        case .preparing, .recording: return true
        default: return false
        }
    }

    var isBusy: Bool {
        switch phase {
        case .idle, .failed: return false
        default: return true
        }
    }

    var currentSession: MeetingSession? {
        currentSessionID.flatMap { environment.store.session($0) }
    }

    /// Where the notch should land when the user opens it.
    var preferredContent: NotchContent {
        switch phase {
        case .preparing, .recording: return .live
        case .finishing, .analyzing: return .processing
        case .idle, .failed:
            if phase == .idle, environment.meetingWatcher.prompt != nil { return .greeting }
            if let id = unseenSessionID { return .session(id) }
            return .home
        }
    }

    func speakerNames(for session: MeetingSession?) -> SpeakerNames {
        let them = session?.calendarEvent?.attendeeSummary.nilIfEmpty ?? "Karşı taraf"
        return SpeakerNames(me: environment.settings.myName.nilIfEmpty ?? "Ben", them: them)
    }

    // MARK: - Start

    func start(mode: CaptureMode, event: CalendarEventInfo?) {
        guard !isBusy else {
            NotchRouter.shared.open(preferredContent, reason: .click)
            return
        }
        environment.meetingWatcher.dismiss()
        phase = .preparing("Mikrofon izni kontrol ediliyor…")
        NotchRouter.shared.open(.live, reason: .click)
        NotchRouter.shared.releaseFocus()

        Task {
            do {
                try await ensureMicrophonePermission()

                phase = .preparing("Whisper hazırlanıyor…")
                async let issues = prefetchIssues(for: event, test: startsTestRecording)
                let engine = try await environment.whisper.prepare()
                prefetchedIssues = await issues

                let title = event?.title ?? (mode == .room ? "Ortam kaydı" : "Toplantı")
                var session = MeetingSession(title: title, startedAt: Date(), mode: mode, calendarEvent: event)
                #if DEBUG
                session.isTest = startsTestRecording ? true : nil
                nextRecordingIsTest = false
                #endif
                environment.store.upsert(session)
                currentSessionID = session.id

                let makeTranscriber = { (captureMode: CaptureMode) in
                    LiveTranscriber(
                        engine: engine,
                        mode: captureMode,
                        language: self.environment.settings.whisperLanguage,
                        vocabularyPrompt: self.vocabularyPrompt(event: event, issues: self.prefetchedIssues ?? []),
                        echoMode: self.environment.settings.echoMode
                    )
                }
                var transcriber = makeTranscriber(mode)
                #if DEBUG
                transcriber.logsLevels = transcriberLogsLevels
                transcriberLogsLevels = false
                #endif
                do {
                    try transcriber.start()
                } catch let error as AudioCaptureError where mode == .meeting && error.isSystemAudioFailure {
                    // No system audio (tap refused or device busy): keep the meeting going on the mic alone.
                    logger.error("System audio unavailable, falling back to mic only: \(error.localizedDescription, privacy: .public)")
                    transcriber = makeTranscriber(.room)
                    try transcriber.start()
                    environment.store.update(session.id) {
                        $0.mode = .room
                        $0.errorMessage = "Sistem sesi alınamadı; yalnızca mikrofon dinlendi. (\(error.localizedDescription))"
                    }
                }
                self.transcriber = transcriber
                transcriberCancellable = transcriber.objectWillChange.sink { [weak self] _ in
                    self?.objectWillChange.send()
                }
                phase = .recording
                startAutosave()
                logger.info("Recording started (\(mode.rawValue, privacy: .public))")
            } catch {
                logger.error("Start failed: \(error.localizedDescription, privacy: .public)")
                transcriber?.cancel()
                transcriber = nil
                if let id = currentSessionID {
                    environment.store.delete(id)
                    currentSessionID = nil
                }
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func ensureMicrophonePermission() async throws {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return
        case .notDetermined:
            if await AVCaptureDevice.requestAccess(for: .audio) { return }
            throw RecorderError.microphoneDenied
        default:
            throw RecorderError.microphoneDenied
        }
    }

    private func prefetchIssues(for event: CalendarEventInfo?, test: Bool) async -> [LinearIssue]? {
        guard environment.linear.isConnected, !test else { return nil }
        let emails = event?.attendees.compactMap(\.email) ?? []
        return try? await environment.linear.fetchCandidateIssues(attendeeEmails: emails)
    }

    /// Whisper's prompt biases spelling toward names and issue titles it will hear.
    private func vocabularyPrompt(event: CalendarEventInfo?, issues: [LinearIssue]) -> String? {
        var parts: [String] = []
        if let event {
            parts.append(event.title)
            parts.append(contentsOf: event.attendees.map(\.name))
        }
        parts.append(contentsOf: issues.prefix(12).map(\.title))
        let prompt = parts.joined(separator: ", ")
        return prompt.isEmpty ? nil : String(prompt.prefix(600))
    }

    private func startAutosave() {
        autosaveTimer?.invalidate()
        autosaveTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.autosave() }
        }
    }

    private func autosave() {
        guard let id = currentSessionID, let transcriber else { return }
        environment.store.update(id) { $0.segments = transcriber.segments }
    }

    // MARK: - Recovery

    /// At launch: sessions a quit or crash left unfinished, with speech saved, go through the normal
    /// pipeline one after another (cleanup → analysis → Notion; Notion skips what it already has).
    func recoverInterruptedSessions() {
        let ids = environment.store.takeRecoveredForAnalysis()
        guard !ids.isEmpty else { return }
        logger.info("Recovering \(ids.count) interrupted session(s)")
        Task {
            for id in ids {
                // A recording the user started meanwhile wins; the session stays "analyzing" and is
                // picked up again at the next launch.
                guard phase == .idle else { break }
                await analyze(id)
            }
        }
    }

    // MARK: - Stop

    func stop(trigger: StopTrigger) {
        logger.info("Stop requested: \(trigger.logMessage, privacy: .public) (phase: \(String(describing: self.phase), privacy: .public))")
        guard phase == .recording, let transcriber, let id = currentSessionID else { return }
        autosaveTimer?.invalidate()
        phase = .finishing("Kalan ses yazıya dökülüyor…")
        pipeline = PipelineProgress(startedAt: Date())
        NotchRouter.shared.open(.processing, reason: .click)
        environment.store.update(id) {
            $0.endedAt = Date()
            $0.status = .transcribing
        }

        Task {
            let raw = await transcriber.finish()
            let segments = TranscriptMerger.merge(raw)
            self.transcriber = nil
            transcriberCancellable = nil
            environment.store.update(id) {
                $0.rawSegments = raw
                $0.segments = segments
                $0.status = .analyzing
            }
            if segments.isEmpty {
                environment.store.update(id) {
                    $0.status = .failed
                    $0.errorMessage = "Hiç konuşma yakalanmadı. Mikrofon ve sistem sesi izinlerini kontrol et."
                }
                finish(id)
                return
            }
            await analyze(id)
        }
    }

    func cancel(trigger: StopTrigger) {
        logger.info("Cancel requested: \(trigger.logMessage, privacy: .public) (phase: \(String(describing: self.phase), privacy: .public))")
        autosaveTimer?.invalidate()
        transcriber?.cancel()
        transcriber = nil
        transcriberCancellable = nil
        if let id = currentSessionID {
            environment.store.delete(id)
        }
        currentSessionID = nil
        phase = .idle
        pipeline = nil
        NotchRouter.shared.open(.home, reason: .click)
    }

    /// App is quitting: keep whatever was transcribed so far.
    func emergencyStop() {
        if currentSessionID != nil {
            logger.info("Stop requested: \(StopTrigger.terminate.logMessage, privacy: .public)")
        }
        autosaveTimer?.invalidate()
        if let id = currentSessionID, let transcriber {
            let segments = transcriber.segments
            transcriber.cancel()
            environment.store.update(id) {
                $0.segments = segments
                $0.endedAt = Date()
                $0.status = segments.isEmpty ? .failed : .done
                $0.errorMessage = "Kayıt, qullaq kapatıldığı için yarıda kaldı."
            }
        }
    }

    func dismissFailure() {
        if case .failed = phase { phase = .idle }
    }

    // MARK: - Analysis

    func reanalyze(_ id: UUID) {
        guard !isBusy else { return }
        currentSessionID = id
        NotchRouter.shared.open(.processing, reason: .click)
        Task { await analyze(id) }
    }

    private func analyze(_ id: UUID) async {
        guard environment.store.session(id) != nil else { return }
        #if DEBUG
        // Test recordings stop here, whatever ended them: no cleanup, analysis, Linear or Notion.
        if let session = environment.store.session(id), TestRecording.blocksIntegrations(session) {
            environment.store.update(id) { $0 = TestRecording.closed($0) }
            logger.info("Test recording closed without Claude, Linear or Notion")
            phase = .idle
            pipeline = nil
            currentSessionID = nil
            NotchRouter.shared.open(.session(id), reason: .notification)
            return
        }
        #endif
        currentSessionID = id
        if pipeline == nil { pipeline = PipelineProgress(startedAt: Date()) }

        phase = .analyzing("Claude bağlantısı kontrol ediliyor…")
        await environment.claude.refreshStatus()
        guard case .ready = environment.claude.status else {
            environment.store.update(id) {
                $0.status = .done
                $0.errorMessage = "Claude bağlı değil. Ayarlar'dan bağlayıp \"Yeniden analiz et\"e bas."
            }
            finish(id)
            return
        }

        var issues: [LinearIssue] = []
        if environment.linear.isConnected {
            phase = .analyzing("Linear görevlerin alınıyor…")
            let emails = environment.store.session(id)?.calendarEvent?.attendees.compactMap(\.email) ?? []
            do {
                issues = try await environment.linear.fetchCandidateIssues(attendeeEmails: emails)
            } catch {
                logger.error("Linear fetch failed: \(error.localizedDescription, privacy: .public)")
                issues = prefetchedIssues ?? []
            }
        }
        prefetchedIssues = nil

        // Fix speech-to-text errors once, before chunking; reanalysis reuses the cleaned text.
        if let pending = environment.store.session(id), pending.cleanup == nil, !pending.segments.isEmpty {
            await cleanTranscript(id, issues: issues)
        }
        pipeline?.finishTranscript(at: Date())
        guard let session = environment.store.session(id) else { return }

        do {
            let extractor = TaskContextExtractor(claude: environment.claude)
            let analysis = try await extractor.analyze(
                session: session,
                issues: issues,
                names: speakerNames(for: session),
                previousTaskTitles: session.analysis?.tasks?.map(\.title) ?? []
            ) { [weak self] message in
                self?.phase = .analyzing(message)
            }
            environment.store.update(id) {
                // Reanalysis must not forget comments already posted or issues already created.
                $0.analysis = AnalysisCarryOver.apply(old: $0.analysis, to: analysis)
                $0.status = .done
                $0.errorMessage = InterruptedSessionRecovery.message(
                    interrupted: $0.interruptedAt != nil,
                    analysisNote: issues.isEmpty && !self.environment.linear.isConnected
                        ? "Linear bağlı olmadığı için görev eşleştirmesi yapılmadı."
                        : nil
                )
            }
        } catch {
            logger.error("Analysis failed: \(error.localizedDescription, privacy: .public)")
            environment.store.update(id) {
                $0.status = .done
                $0.errorMessage = "Analiz başarısız: \(error.localizedDescription)"
            }
        }
        let tasks = environment.store.session(id)?.analysis?.tasks ?? []
        let unsent = tasks.filter { $0.notionPageID == nil }.count
        let willSend = environment.settings.notionAutoSend && environment.notion.isConfigured && unsent > 0
        pipeline?.finishTasks(count: tasks.count, notionTotal: willSend ? unsent : nil)
        if environment.settings.notionAutoSend, environment.notion.isConfigured {
            await syncToNotion(id)
        }
        environment.store.exportMarkdown(id, names: speakerNames(for: environment.store.session(id)))
        finish(id)
    }

    // MARK: - Notion

    /// "Notion'a gönder": an explicit send, also when automatic sending is off.
    func sendToNotion(sessionID: UUID) {
        let key = "notion:\(sessionID.uuidString)"
        guard !busyActions.contains(key) else { return }
        busyActions.insert(key)
        Task {
            defer { busyActions.remove(key) }
            await syncToNotion(sessionID)
        }
    }

    /// Sends the session's unsent tasks. Failures are recorded on the session, never thrown:
    /// the analysis is done either way and the send can be repeated without duplicates.
    private func syncToNotion(_ id: UUID) async {
        guard let session = environment.store.session(id), let tasks = session.analysis?.tasks, !tasks.isEmpty else { return }
        #if DEBUG
        if TestRecording.blocksIntegrations(session) { return }
        #endif
        guard tasks.contains(where: { $0.notionPageID == nil }) else { return }
        if case .analyzing = phase { phase = .analyzing("Notion'a gönderiliyor…") }
        // The processing screen names the database; read it (read-only) if no check has yet.
        if environment.notion.databaseTitle == nil {
            Task { await environment.notion.checkConnection() }
        }
        do {
            let sync = NotionTaskSync(client: try environment.notion.makeClient(), databaseID: environment.settings.notionDatabaseID)
            guard !environment.settings.notionDatabaseID.isEmpty else { throw NotionError.missingDatabase }
            let created = try await sync.send(tasks, session: session) { [weak self] title, page in
                self?.pipeline?.notionPageCreated()
                self?.environment.store.update(id) { session in
                    guard let index = session.analysis?.tasks?.firstIndex(where: { $0.title == title }) else { return }
                    session.analysis?.tasks?[index].notionPageID = page.id
                    session.analysis?.tasks?[index].notionPageURL = page.url
                    session.analysis?.tasks?[index].notionSentAt = Date()
                }
            }
            environment.store.update(id) { $0.notionError = nil }
            pipeline?.finishNotion()
            logger.info("Notion: \(created) pages created")
        } catch {
            logger.error("Notion send failed: \(error.localizedDescription, privacy: .public)")
            environment.store.update(id) { $0.notionError = "Notion'a gönderilemedi: \(error.localizedDescription)" }
        }
    }

    /// The cleanup pass: Claude's corrections replace `segments`; the Whisper output stays in
    /// `rawSegments`. Never fatal: on failure the analysis runs on the uncorrected text.
    private func cleanTranscript(_ id: UUID, issues: [LinearIssue]) async {
        guard let session = environment.store.session(id) else { return }
        phase = .analyzing("Metin düzeltiliyor…")
        let names = speakerNames(for: session)
        let viewerName = environment.linear.viewer?.name
        let people = [environment.settings.myName, viewerName ?? ""] + (session.calendarEvent?.attendees.map(\.name) ?? [])
        let dictionary = CleanupDictionary(people: people, issues: issues, extraTerms: [session.title])
        let model = environment.settings.cleanupModel.nilIfEmpty ?? AppSettings.defaultCleanupModel
        let outcome = await TranscriptCleaner.run(
            segments: session.segments,
            dictionary: dictionary,
            names: names,
            claude: environment.claude,
            model: model,
            effort: environment.settings.cleanupEffort.nilIfEmpty ?? AppSettings.defaultCleanupEffort
        ) { [weak self] message in
            self?.phase = .analyzing(message)
        }
        logger.info("Cleanup: \(outcome.result.applied) edited, \(outcome.result.rejected) rejected, \(outcome.failedBatches)/\(outcome.batchCount) batches failed")
        guard outcome.failedBatches < outcome.batchCount else { return }
        environment.store.update(id) {
            if $0.rawSegments == nil { $0.rawSegments = $0.segments }
            $0.segments = outcome.result.segments
            $0.cleanup = TranscriptCleanupInfo(
                model: model,
                editedSegments: outcome.result.applied,
                rejectedEdits: outcome.result.rejected,
                batches: outcome.batchCount,
                failedBatches: outcome.failedBatches,
                finishedAt: Date()
            )
        }
    }

    private func finish(_ id: UUID) {
        phase = .idle
        pipeline = nil
        currentSessionID = nil
        unseenSessionID = id
        NotchRouter.shared.open(.session(id), reason: .notification)
        NotchRouter.shared.bounce()
        NSSound(named: "Glass")?.play()
    }

    // MARK: - Linear actions (explicit user clicks only)

    func postToLinear(sessionID: UUID, issueIdentifier: String) {
        #if DEBUG
        if TestRecording.blocksIntegrations(environment.store.session(sessionID)) { return }
        #endif
        guard let session = environment.store.session(sessionID),
              let context = session.analysis?.taskContexts.first(where: { $0.issueIdentifier == issueIdentifier }),
              !busyActions.contains(issueIdentifier) else { return }
        busyActions.insert(issueIdentifier)
        Task {
            defer { busyActions.remove(issueIdentifier) }
            do {
                let body = LinearCommentFormatter.comment(for: context, session: session)
                let url = try await environment.linear.postComment(issueId: context.issueId, body: body)
                environment.store.update(sessionID) { session in
                    guard let index = session.analysis?.taskContexts.firstIndex(where: { $0.issueIdentifier == issueIdentifier }) else { return }
                    session.analysis?.taskContexts[index].postedCommentURL = url ?? context.issueURL ?? "posted"
                }
            } catch {
                actionError = "Linear'a yazılamadı: \(error.localizedDescription)"
            }
        }
    }

    func createIssue(sessionID: UUID, suggestionID: UUID) {
        #if DEBUG
        if TestRecording.blocksIntegrations(environment.store.session(sessionID)) { return }
        #endif
        guard let session = environment.store.session(sessionID),
              let suggestion = session.analysis?.newTaskSuggestions.first(where: { $0.id == suggestionID }) else { return }
        let key = suggestionID.uuidString
        guard !busyActions.contains(key) else { return }
        guard let teamID = environment.settings.linearDefaultTeamID ?? environment.linear.teams.first?.id else {
            actionError = "Linear takımı bulunamadı. Ayarlar'dan varsayılan takımı seç."
            return
        }
        busyActions.insert(key)
        Task {
            defer { busyActions.remove(key) }
            do {
                let description = LinearCommentFormatter.issueDescription(for: suggestion, session: session)
                let created = try await environment.linear.createIssue(teamId: teamID, title: suggestion.title, description: description)
                environment.store.update(sessionID) { session in
                    guard let index = session.analysis?.newTaskSuggestions.firstIndex(where: { $0.id == suggestionID }) else { return }
                    session.analysis?.newTaskSuggestions[index].createdIssueIdentifier = created.identifier
                    session.analysis?.newTaskSuggestions[index].createdIssueURL = created.url
                }
            } catch {
                actionError = "Görev oluşturulamadı: \(error.localizedDescription)"
            }
        }
    }
    // MARK: - Linear task send (one explicit click)

    nonisolated static func linearTaskKey(_ sessionID: UUID, _ title: String) -> String {
        "linear-task:\(sessionID.uuidString):\(title)"
    }

    /// "Linear'a gönder" for the ticked tasks: comments on matched issues, new issues in `teamID`
    /// for the rest. Already sent or in-flight tasks are skipped.
    func sendTasksToLinear(sessionID: UUID, titles: Set<String>, teamID: String?) {
        guard let session = environment.store.session(sessionID) else { return }
        #if DEBUG
        if TestRecording.blocksIntegrations(session) { return }
        #endif
        let tasks = LinearTaskSender.pending(session.analysis?.tasks ?? [], titles: titles).filter {
            linearTaskStates[Self.linearTaskKey(sessionID, $0.title)] != .sending
        }
        guard !tasks.isEmpty else { return }
        if LinearTaskSender.needsTeam(tasks), teamID == nil {
            actionError = "Önce bir Linear takımı seç."
            return
        }
        #if DEBUG
        if environment.settings.linearDryRun {
            dryRunTasksToLinear(session: session, tasks: tasks, teamID: teamID)
            return
        }
        #endif
        for task in tasks { linearTaskStates[Self.linearTaskKey(sessionID, task.title)] = .sending }
        Task {
            let client: LinearGraphQLClient
            do {
                client = try await environment.linear.authorizedClient()
            } catch {
                for task in tasks {
                    linearTaskStates[Self.linearTaskKey(sessionID, task.title)] = .failed(error.localizedDescription)
                }
                return
            }
            let sender = LinearTaskSender(
                client: client,
                teamID: teamID,
                viewerID: environment.linear.viewer?.id,
                myNames: [environment.settings.myName]
            )
            var sent = 0
            await sender.send(tasks, session: session) { _ in
            } onSent: { title, outcome in
                sent += 1
                linearTaskStates[Self.linearTaskKey(sessionID, title)] = nil
                environment.store.update(sessionID) { session in
                    guard let index = session.analysis?.tasks?.firstIndex(where: { $0.title == title }) else { return }
                    session.analysis?.tasks?[index].apply(outcome)
                }
            } onFailed: { title, error in
                logger.error("Linear task send failed: \(error.localizedDescription, privacy: .public)")
                linearTaskStates[Self.linearTaskKey(sessionID, title)] = .failed(error.localizedDescription)
            }
            logger.info("Linear: \(sent)/\(tasks.count) tasks sent")
        }
    }

    #if DEBUG
    /// The last "Linear kuru deneme" result, shown over the session detail until closed.
    @Published var linearDryRun: LinearDryRunReport?
    @Published private(set) var linearDryRunRunning = false

    /// DEBUG "Linear kuru deneme": works out what would be written (read queries only) and shows
    /// it. Nothing is sent and nothing is stored on the tasks.
    private func dryRunTasksToLinear(session: MeetingSession, tasks: [MeetingTask], teamID: String?) {
        guard !linearDryRunRunning else { return }
        linearDryRunRunning = true
        Task {
            defer { linearDryRunRunning = false }
            let client: LinearGraphQLClient
            do {
                client = try await environment.linear.authorizedClient()
            } catch {
                actionError = "Kuru deneme: \(error.localizedDescription)"
                return
            }
            let sender = LinearTaskSender(
                client: client,
                teamID: teamID,
                viewerID: environment.linear.viewer?.id,
                myNames: [environment.settings.myName]
            )
            let teams = environment.linear.teams
            let report = await sender.dryRun(tasks, session: session) { id in
                teams.first { $0.id == id }.map { "\($0.name) (\($0.key))" } ?? id
            }
            logger.info("Linear dry run: \(report.items.count) task(s), nothing sent")
            for line in report.logLines {
                logger.info("\(line, privacy: .public)")
            }
            linearDryRun = report
        }
    }
    #endif

    #if DEBUG
    /// DEBUG: qullaq://debug/record?mode=meeting|room&echo=on|off|auto starts a test recording
    /// (see TestRecording: it never reaches Claude, Linear or Notion); qullaq://debug/stop ends it.
    func debugRecord(mode: CaptureMode, echo: EchoCancellationMode?) {
        guard !isBusy else { return }
        if let echo { environment.settings.echoMode = echo }
        nextRecordingIsTest = true
        transcriberLogsLevels = true
        logger.info("Test recording: mode=\(mode.rawValue, privacy: .public) echo=\(self.environment.settings.echoMode.rawValue, privacy: .public)")
        start(mode: mode, event: nil)
    }

    /// Test recordings log each source's 2 s peak level (for the echo / AEC checks).
    private var transcriberLogsLevels = false
    #endif

    #if DEBUG
    /// DEBUG: shows the pipeline at `step` without a meeting (qullaq://debug/processing?step=2);
    /// step 0 hands back to idle.
    func debugShowPipeline(step: Int) {
        guard step > 0 else {
            pipeline = nil
            phase = .idle
            return
        }
        var progress = PipelineProgress(startedAt: Date().addingTimeInterval(-1.2))
        if step >= 2 { progress.finishTranscript(at: Date()) }
        if step >= 3 {
            progress.finishTasks(count: 6, notionTotal: 6)
            for _ in 0..<4 { progress.notionPageCreated() }
        }
        pipeline = progress
        phase = .analyzing(step == 2 ? "Claude parça 2/3'ü okuyor…" : step == 3 ? "Notion'a gönderiliyor…" : "Metin düzeltiliyor (1/2)…")
        NotchRouter.shared.open(.processing, reason: .click)
    }
    #endif

}

enum RecorderError: LocalizedError {
    case microphoneDenied

    var errorDescription: String? {
        switch self {
        case .microphoneDenied:
            return "Mikrofon izni yok. Sistem Ayarları › Gizlilik › Mikrofon'dan qullaq'a izin ver."
        }
    }
}

extension AudioCaptureError {
    /// Failures of the Core Audio tap path, as opposed to the microphone.
    var isSystemAudioFailure: Bool {
        switch self {
        case .tapCreationFailed, .aggregateDeviceFailed, .ioProcFailed, .coreAudio: return true
        default: return false
        }
    }
}
