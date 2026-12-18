//
//  SessionStore.swift
//  Qullaq
//
//  Sessions persist as one JSON file each in Application Support/Qullaq/Sessions.
//

import Foundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "SessionStore")

@MainActor
final class SessionStore: ObservableObject {
    /// Newest first.
    @Published private(set) var sessions: [MeetingSession] = []

    let directory: URL

    private let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    init(directory: URL = AppSettings.supportDirectory.appendingPathComponent("Sessions", isDirectory: true)) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Interrupted sessions with speech, waiting for the recorder to run them through the pipeline.
    /// Taken once (`takeRecoveredForAnalysis`), so no session is analyzed twice.
    private(set) var recoveredForAnalysis: [UUID] = []

    func takeRecoveredForAnalysis() -> [UUID] {
        defer { recoveredForAnalysis = [] }
        return recoveredForAnalysis
    }

    func load() {
        recoveredForAnalysis = []
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var loaded: [MeetingSession] = []
        for file in files where file.pathExtension == "json" {
            do {
                let decoded = try decoder.decode(MeetingSession.self, from: Data(contentsOf: file))
                // A session left "recording"/"transcribing"/"analyzing" means the app died mid-meeting.
                let (session, outcome) = InterruptedSessionRecovery.recover(decoded, now: Date())
                if outcome != .untouched {
                    logger.info("Recovered interrupted session \(session.id.uuidString, privacy: .public): \(String(describing: outcome), privacy: .public)")
                    write(session)
                }
                if outcome == .needsAnalysis { recoveredForAnalysis.append(session.id) }
                loaded.append(session)
            } catch {
                logger.error("Could not read \(file.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        sessions = loaded.sorted { $0.startedAt > $1.startedAt }
    }

    func session(_ id: UUID) -> MeetingSession? {
        sessions.first { $0.id == id }
    }

    func upsert(_ session: MeetingSession) {
        if let index = sessions.firstIndex(where: { $0.id == session.id }) {
            sessions[index] = session
        } else {
            sessions.insert(session, at: 0)
            sessions.sort { $0.startedAt > $1.startedAt }
        }
        write(session)
    }

    func update(_ id: UUID, _ change: (inout MeetingSession) -> Void) {
        guard var session = session(id) else { return }
        change(&session)
        upsert(session)
    }

    func delete(_ id: UUID) {
        sessions.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: fileURL(id))
        try? FileManager.default.removeItem(at: markdownURL(id))
    }

    /// Writes the Markdown export next to the JSON and returns its URL.
    @discardableResult
    func exportMarkdown(_ id: UUID, names: SpeakerNames) -> URL? {
        guard let session = session(id) else { return nil }
        let url = markdownURL(id)
        do {
            try TranscriptFormatter.markdown(for: session, names: names).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            logger.error("Markdown export failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func write(_ session: MeetingSession) {
        do {
            let data = try encoder.encode(session)
            try data.write(to: fileURL(session.id), options: .atomic)
        } catch {
            logger.error("Could not save session: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func fileURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    private func markdownURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).md")
    }
}
