//
//  WhisperModelManager.swift
//  Qullaq
//
//  Downloads (once) and loads the WhisperKit model chosen in settings.
//  Models live in ~/Library/Application Support/Qullaq/Models.
//

import Combine
import Foundation
import os.log
import WhisperKit

private let logger = Logger(subsystem: "com.qullaq.app", category: "Whisper")

struct WhisperModelOption: Identifiable, Hashable {
    /// WhisperKit variant name, e.g. "large-v3-v20240930_turbo".
    let id: String
    let label: String
    let sizeLabel: String
}

@MainActor
final class WhisperModelManager: ObservableObject {
    enum State: Equatable {
        case notInstalled
        case downloading(Double)
        case installed
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var state: State = .notInstalled

    static let availableModels: [WhisperModelOption] = [
        WhisperModelOption(id: "large-v3-v20240930_turbo", label: "Large v3 Turbo", sizeLabel: "~1,6 GB"),
        WhisperModelOption(id: "large-v3-v20240930_626MB", label: "Large v3 Turbo (sıkıştırılmış)", sizeLabel: "~630 MB"),
        WhisperModelOption(id: "small", label: "Small", sizeLabel: "~480 MB"),
        WhisperModelOption(id: "base", label: "Base", sizeLabel: "~150 MB"),
    ]

    nonisolated static let repo = "argmaxinc/whisperkit-coreml"

    nonisolated static var modelsDirectory: URL {
        let dir = AppSettings.supportDirectory.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var modelName: String { AppSettings.shared.whisperModel }

    private var engine: WhisperEngine?
    private var engineVariant: String?
    private var loadTask: Task<WhisperEngine, Error>?
    private var loadingVariant: String?
    private var cancellables = Set<AnyCancellable>()

    init() {
        AppSettings.shared.$whisperModel
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Settings publish before the value is stored; read it on the next turn.
                self?.refreshInstalledState()
            }
            .store(in: &cancellables)
        refreshInstalledState()
    }

    // MARK: - Public

    func refreshInstalledState() {
        let variant = modelName
        if loadingVariant == variant, loadTask != nil { return }  // download/load in progress
        if engine != nil, engineVariant == variant {
            state = .ready
        } else if Self.localModelFolder(for: variant) != nil {
            state = .installed
        } else {
            state = .notInstalled
        }
    }

    func prepareInBackground() {
        Task { [weak self] in
            do {
                _ = try await self?.prepare()
            } catch {
                logger.error("Background Whisper prepare failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Returns a loaded engine for the selected model, downloading it first if needed.
    func prepare() async throws -> WhisperEngine {
        let variant = modelName
        if let engine, engineVariant == variant {
            return engine
        }
        if let loadTask, loadingVariant == variant {
            return try await loadTask.value
        }

        let reportProgress: @Sendable (Double) -> Void = { [weak self] fraction in
            Task { @MainActor in
                guard let self, case .downloading = self.state else { return }
                self.state = .downloading(fraction)
            }
        }

        let task = Task<WhisperEngine, Error> { [weak self] in
            let folder: URL
            if let local = Self.localModelFolder(for: variant) {
                folder = local
            } else {
                self?.state = .downloading(0)
                folder = try await WhisperKit.download(
                    variant: variant,
                    downloadBase: Self.modelsDirectory,
                    from: Self.repo,
                    progressCallback: { progress in
                        reportProgress(progress.fractionCompleted)
                    }
                )
            }

            self?.state = .loading
            let config = WhisperKitConfig(
                model: variant,
                downloadBase: Self.modelsDirectory,
                modelRepo: Self.repo,
                modelFolder: folder.path,
                tokenizerFolder: Self.modelsDirectory,
                verbose: false,
                logLevel: .error,
                prewarm: true,
                load: true,
                download: false
            )
            let pipe = try await WhisperKit(config)
            return WhisperEngine(pipe: pipe, modelName: variant)
        }
        loadTask = task
        loadingVariant = variant

        do {
            let loaded = try await task.value
            if loadingVariant == variant {
                loadTask = nil
                loadingVariant = nil
            }
            engine = loaded
            engineVariant = variant
            state = modelName == variant ? .ready : state
            logger.info("Whisper model ready: \(variant, privacy: .public)")
            return loaded
        } catch {
            if loadingVariant == variant {
                loadTask = nil
                loadingVariant = nil
            }
            state = .failed(Self.describe(error))
            throw error
        }
    }

    func deleteModel() {
        let variant = modelName
        if engineVariant == variant {
            engine = nil
            engineVariant = nil
        }
        if let folder = Self.localModelFolder(for: variant) {
            do {
                try FileManager.default.removeItem(at: folder)
            } catch {
                logger.error("Could not delete model: \(error.localizedDescription, privacy: .public)")
            }
        }
        refreshInstalledState()
    }

    // MARK: - Local files

    /// HubApi layout: <downloadBase>/models/argmaxinc/whisperkit-coreml/openai_whisper-<variant>
    nonisolated static func repoDirectory() -> URL {
        modelsDirectory
            .appendingPathComponent("models", isDirectory: true)
            .appendingPathComponent(repo, isDirectory: true)
    }

    /// A downloaded, complete model folder for `variant`, if any.
    nonisolated static func localModelFolder(for variant: String) -> URL? {
        let fm = FileManager.default
        let base = repoDirectory()
        guard let entries = try? fm.contentsOfDirectory(atPath: base.path) else { return nil }

        let exact = "openai_whisper-\(variant)"
        let candidates = entries.contains(exact) ? [exact] : entries.filter { $0.hasSuffix(variant) }.sorted()
        for name in candidates {
            let folder = base.appendingPathComponent(name, isDirectory: true)
            let required = ["AudioEncoder.mlmodelc", "TextDecoder.mlmodelc", "MelSpectrogram.mlmodelc"]
            if required.allSatisfy({ fm.fileExists(atPath: folder.appendingPathComponent($0).path) }) {
                return folder
            }
        }
        return nil
    }

    nonisolated private static func describe(_ error: Error) -> String {
        if let urlError = error as? URLError, urlError.code == .notConnectedToInternet {
            return "Model indirilemedi: internet bağlantısı yok."
        }
        return "Whisper hazırlanamadı: \(error.localizedDescription)"
    }
}
