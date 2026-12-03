//
//  SetupChecklist.swift
//  Qullaq
//
//  What Qullaq needs before it can do its job, as a list of steps with a state each. Pure, so
//  the setup screen and home's "Kurulum · n/m" row read the same thing and tests can check it.
//

import Foundation

struct SetupStep: Identifiable, Equatable {
    enum ID: String, CaseIterable {
        case claude, whisper, calendar, linear, notion
    }

    enum State: Equatable {
        /// Ready; the label goes into the green badge ("Bağlı", "Hazır").
        case done(String)
        /// Something is running ("Kontrol ediliyor", "İndiriliyor %42").
        case working(String)
        /// Needs the user; `action` is the button title.
        case pending(action: String)
        /// Went wrong; `message` explains, `action` is the fix.
        case failed(message: String, action: String)

        var isDone: Bool {
            if case .done = self { return true }
            return false
        }
    }

    let id: ID
    let title: String
    let detail: String
    /// Linear and Notion: Qullaq works without them.
    let optional: Bool
    let state: State

    /// Monogram for the 28 pt tile.
    var letter: String { String(title.prefix(1)) }
}

enum SetupChecklist {
    struct Inputs: Equatable {
        var claude: ClaudeService.Status
        var whisper: WhisperModelManager.State
        var calendarAuthorized: Bool
        var linearConnected: Bool
        var notionConfigured: Bool
    }

    static func steps(_ inputs: Inputs) -> [SetupStep] {
        [
            SetupStep(id: .claude, title: "Claude", detail: "Metni düzeltir, kararları ve taskları çıkarır",
                      optional: false, state: claudeState(inputs.claude)),
            SetupStep(id: .whisper, title: "Whisper modeli", detail: "Konuşmayı cihazında yazıya döker",
                      optional: false, state: whisperState(inputs.whisper)),
            SetupStep(id: .calendar, title: "Takvim", detail: "Toplantı başlarken haber veririm",
                      optional: false, state: inputs.calendarAuthorized ? .done("İzin verildi") : .pending(action: "İzin ver")),
            SetupStep(id: .linear, title: "Linear", detail: "Taskları açık issue'larla eşleştirir · isteğe bağlı",
                      optional: true, state: inputs.linearConnected ? .done("Bağlı") : .pending(action: "Bağla")),
            SetupStep(id: .notion, title: "Notion", detail: "Taskları ekibin veritabanına yazar · isteğe bağlı",
                      optional: true, state: inputs.notionConfigured ? .done("Bağlı") : .pending(action: "Bağla")),
        ]
    }

    /// Home's one-line wording for a step: what is done, or what to do.
    static func homeTitle(_ step: SetupStep) -> String {
        let done = step.state.isDone
        switch step.id {
        case .claude: return done ? "Claude hazır" : "Claude'a giriş yap"
        case .whisper: return done ? "Whisper modeli hazır" : "Whisper modelini indir"
        case .calendar: return done ? "Takvim izni verildi" : "Takvime izin ver"
        case .linear: return done ? "Linear bağlı" : "Linear'ı bağla"
        case .notion: return done ? "Notion bağlı" : "Notion'u bağla"
        }
    }

    /// "3/5 hazır".
    static func summary(_ steps: [SetupStep]) -> String {
        "\(steps.filter(\.state.isDone).count)/\(steps.count) hazır"
    }

    /// Steps Qullaq cannot work without that are not done yet (home shows the setup row while > 0).
    static func pendingRequired(_ steps: [SetupStep]) -> Int {
        steps.filter { !$0.optional && !$0.state.isDone }.count
    }

    static func claudeState(_ status: ClaudeService.Status) -> SetupStep.State {
        switch status {
        case .ready: return .done("Bağlı")
        case .unknown, .checking: return .working("Kontrol ediliyor")
        case .notLoggedIn: return .pending(action: "Giriş yap")
        case .missingAPIKey: return .pending(action: "Anahtar ekle")
        case .cliMissing: return .failed(message: "Claude Code bulunamadı", action: "Ayarlar")
        case .failed(let message): return .failed(message: message, action: "Tekrar dene")
        }
    }

    static func whisperState(_ state: WhisperModelManager.State) -> SetupStep.State {
        switch state {
        case .ready, .installed: return .done("Hazır")
        case .loading: return .working("Yükleniyor")
        case .downloading(let progress): return .working("İndiriliyor %\(Int((progress * 100).rounded()))")
        case .notInstalled: return .pending(action: "İndir")
        case .failed(let message): return .failed(message: message, action: "Tekrar dene")
        }
    }
}
