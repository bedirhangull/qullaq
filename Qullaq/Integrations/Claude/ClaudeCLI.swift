//
//  ClaudeCLI.swift
//  Qullaq
//
//  "Claude login" through the official Claude Code CLI: Qullaq never touches the
//  user's Claude credentials, it just runs `claude -p` with everything trimmed off
//  (no CLAUDE.md, skills, MCP servers or tools) so a call costs ~1k tokens of overhead.
//

import Foundation

struct ClaudeCLIAuthStatus: Sendable, Equatable {
    var loggedIn: Bool
    var authMethod: String?
    var email: String?
}

enum ClaudeCLI {
    static let timeout: TimeInterval = 600

    static var knownPaths: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            "\(home)/.local/bin/claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "\(home)/.claude/local/claude",
            "\(home)/.npm-global/bin/claude",
        ]
    }

    static func resolveExecutable() async -> String? {
        await ProcessRunner.resolveExecutable(named: "claude", knownPaths: knownPaths)
    }

    static func authStatus(executable: String) async throws -> ClaudeCLIAuthStatus {
        let result = try await ProcessRunner.run(executable: executable, arguments: ["auth", "status"], timeout: 20)
        if result.timedOut { throw ClaudeError.timeout }
        guard let json = JSONSchemaEncoding.extractJSONObject(from: result.stdoutString),
              let object = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            // Older CLIs print text; treat a clean exit as logged in.
            if result.status == 0 { return ClaudeCLIAuthStatus(loggedIn: true, authMethod: nil, email: nil) }
            throw ClaudeError.cliFailed(result.stderrString.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return ClaudeCLIAuthStatus(
            loggedIn: object["loggedIn"] as? Bool ?? false,
            authMethod: object["authMethod"] as? String,
            email: object["email"] as? String
        )
    }

    static func arguments(system: String, schemaJSON: String, model: String, effort: String) -> [String] {
        [
            "-p",
            "--safe-mode",
            "--strict-mcp-config",
            "--disable-slash-commands",
            "--tools", "",
            "--no-session-persistence",
            "--output-format", "json",
            "--model", model,
            "--effort", effort,
            "--system-prompt", system,
            "--json-schema", schemaJSON,
        ]
    }

    static func completeJSON(
        executable: String,
        system: String,
        user: String,
        schema: [String: Any],
        model: String,
        effort: String
    ) async throws -> Data {
        let schemaJSON = try JSONSchemaEncoding.string(schema)
        let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("qullaq-claude-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: workDir) }

        let result = try await ProcessRunner.run(
            executable: executable,
            arguments: arguments(system: system, schemaJSON: schemaJSON, model: model, effort: effort),
            stdin: Data(user.utf8),
            currentDirectory: workDir,
            timeout: timeout
        )
        if result.timedOut { throw ClaudeError.timeout }
        return try parsePrintOutput(result.stdout, stderr: result.stderrString, status: result.status)
    }

    /// Parses `claude -p --output-format json` output into the structured JSON payload.
    static func parsePrintOutput(_ stdout: Data, stderr: String = "", status: Int32 = 0) throws -> Data {
        let text = String(decoding: stdout, as: UTF8.self)
        guard let envelopeData = JSONSchemaEncoding.extractJSONObject(from: text),
              let envelope = try? JSONSerialization.jsonObject(with: envelopeData) as? [String: Any] else {
            let message = [stderr, text]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? "çıkış kodu \(status)"
            if message.localizedCaseInsensitiveContains("login") || message.localizedCaseInsensitiveContains("auth") {
                throw ClaudeError.notLoggedIn
            }
            throw ClaudeError.cliFailed(String(message.prefix(400)))
        }

        let resultText = envelope["result"] as? String ?? ""
        if envelope["is_error"] as? Bool == true {
            let lowered = resultText.lowercased()
            if lowered.contains("login") || lowered.contains("not logged in") || lowered.contains("authenticat") {
                throw ClaudeError.notLoggedIn
            }
            throw ClaudeError.cliFailed(String(resultText.prefix(400)))
        }
        if envelope["stop_reason"] as? String == "refusal" {
            throw ClaudeError.refusal(nil)
        }

        if let structured = envelope["structured_output"], !(structured is NSNull),
           JSONSerialization.isValidJSONObject(structured) {
            return try JSONSerialization.data(withJSONObject: structured, options: [.sortedKeys])
        }
        if let data = JSONSchemaEncoding.extractJSONObject(from: resultText) {
            return data
        }
        throw ClaudeError.invalidResponse("yapılandırılmış çıktı yok")
    }
}
