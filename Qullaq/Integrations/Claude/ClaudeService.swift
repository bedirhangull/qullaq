//
//  ClaudeService.swift
//  Qullaq
//
//  "Claude login": either the user's Claude Code session (default) or an API key /
//  `ant auth login` token. Exposes one call: structured JSON completion.
//

import AppKit
import Foundation

@MainActor
final class ClaudeService: ObservableObject {
    enum Status: Equatable {
        case unknown
        case checking
        case ready(String)
        case notLoggedIn
        case cliMissing
        case missingAPIKey
        case failed(String)
    }

    @Published private(set) var status: Status = .unknown

    private let settings = AppSettings.shared
    private var cliPath: String?
    private var antPath: String?

    init() {}

    var isReady: Bool {
        if case .ready = status { return true }
        return false
    }

    var activeModelLabel: String {
        let prefix = settings.claudeMode == .claudeCode ? "claude-code" : "api"
        return "\(prefix):\(settings.claudeModel)"
    }

    // MARK: - Status

    func refreshStatus() async {
        status = .checking
        switch settings.claudeMode {
        case .claudeCode:
            guard let path = await resolveCLI() else {
                status = .cliMissing
                return
            }
            do {
                let auth = try await ClaudeCLI.authStatus(executable: path)
                if auth.loggedIn {
                    let method = auth.authMethod ?? "claude"
                    status = .ready([method, auth.email].compactMap { $0 }.joined(separator: " · "))
                } else {
                    status = .notLoggedIn
                }
            } catch let error as ClaudeError where error == .notLoggedIn {
                status = .notLoggedIn
            } catch {
                status = .failed(error.localizedDescription)
            }
        case .apiKey:
            if let key = Keychain.get(.anthropicAPIKey), !key.isEmpty {
                status = .ready("API anahtarı")
            } else if (try? await antToken()) != nil {
                status = .ready("ant oturumu")
            } else {
                status = .missingAPIKey
            }
        }
    }

    func openLoginInTerminal() {
        Task {
            let path = await resolveCLI() ?? "claude"
            let command = "'\(path.replacingOccurrences(of: "'", with: "'\\''"))' auth login"
            let escaped = command
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            let script = """
            tell application "Terminal"
                activate
                do script "\(escaped)"
            end tell
            """
            _ = try? await ProcessRunner.run(executable: "/usr/bin/osascript", arguments: ["-e", script], timeout: 15)
        }
    }

    func setAPIKey(_ key: String?) {
        let trimmed = key?.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.set(trimmed, for: .anthropicAPIKey)
        Task { await refreshStatus() }
    }

    // MARK: - Completion

    /// Sends one request and returns JSON bytes matching `schema`. `model` / `effort` override
    /// the analysis settings (the transcript cleanup pass uses its own).
    func completeJSON(system: String, user: String, schema: [String: Any], model: String? = nil, effort: String? = nil) async throws -> Data {
        let model = model?.nilIfEmpty ?? (settings.claudeModel.isEmpty ? AppSettings.defaultClaudeModel : settings.claudeModel)
        let effort = effort?.nilIfEmpty ?? (settings.claudeEffort.isEmpty ? "high" : settings.claudeEffort)
        switch settings.claudeMode {
        case .claudeCode:
            guard let path = await resolveCLI() else {
                status = .cliMissing
                throw ClaudeError.cliMissing
            }
            do {
                return try await ClaudeCLI.completeJSON(
                    executable: path, system: system, user: user, schema: schema, model: model, effort: effort
                )
            } catch let error as ClaudeError where error == .notLoggedIn {
                status = .notLoggedIn
                throw error
            }
        case .apiKey:
            let credential = try await resolveCredential()
            return try await AnthropicAPIClient.completeJSON(
                credential: credential, model: model, effort: effort, system: system, user: user, schema: schema
            )
        }
    }

    // MARK: - Private

    private func resolveCLI() async -> String? {
        if let cliPath, FileManager.default.isExecutableFile(atPath: cliPath) { return cliPath }
        cliPath = await ClaudeCLI.resolveExecutable()
        return cliPath
    }

    private func resolveCredential() async throws -> AnthropicCredential {
        if let key = Keychain.get(.anthropicAPIKey), !key.isEmpty {
            return .apiKey(key)
        }
        if let token = try await antToken() {
            return .bearer(token)
        }
        status = .missingAPIKey
        throw ClaudeError.missingAPIKey
    }

    /// Token from `ant auth login` (Claude Console sign-in), refreshed by the CLI on each call.
    private func antToken() async throws -> String? {
        if antPath == nil {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            antPath = await ProcessRunner.resolveExecutable(
                named: "ant",
                knownPaths: ["\(home)/.local/bin/ant", "/opt/homebrew/bin/ant", "/usr/local/bin/ant"]
            )
        }
        guard let antPath else { return nil }
        let result = try await ProcessRunner.run(
            executable: antPath,
            arguments: ["auth", "print-credentials", "--access-token"],
            timeout: 20
        )
        let token = result.stdoutString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.status == 0, !token.isEmpty, !token.contains(" "), !token.hasPrefix("{") else { return nil }
        return token
    }
}
