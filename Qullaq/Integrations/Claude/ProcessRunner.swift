//
//  ProcessRunner.swift
//  Qullaq
//
//  Runs a child process off the main thread with a timeout. stdout and stderr are
//  drained concurrently so a chatty child can never fill a pipe and deadlock.
//

import Foundation

struct ProcessResult: Sendable {
    var status: Int32
    var stdout: Data
    var stderr: Data
    var timedOut: Bool

    var stdoutString: String { String(data: stdout, encoding: .utf8) ?? "" }
    var stderrString: String { String(data: stderr, encoding: .utf8) ?? "" }
}

enum ProcessRunner {
    /// Environment for CLI children: the app's own environment (GUI apps get a thin PATH)
    /// plus the usual install locations, minus variables that make Claude Code think it
    /// is nested inside another Claude Code session.
    static var cliEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extra = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", "\(home)/.claude/local"]
        let current = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = (extra + [current]).joined(separator: ":")
        for key in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT"] {
            env.removeValue(forKey: key)
        }
        return env
    }

    static func run(
        executable: String,
        arguments: [String],
        stdin: Data? = nil,
        currentDirectory: URL? = nil,
        environment: [String: String]? = nil,
        timeout: TimeInterval
    ) async throws -> ProcessResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let result = try runSync(
                        executable: executable,
                        arguments: arguments,
                        stdin: stdin,
                        currentDirectory: currentDirectory,
                        environment: environment,
                        timeout: timeout
                    )
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private final class OutputBox: @unchecked Sendable {
        var stdout = Data()
        var stderr = Data()
    }

    private static func runSync(
        executable: String,
        arguments: [String],
        stdin: Data?,
        currentDirectory: URL?,
        environment: [String: String]?,
        timeout: TimeInterval
    ) throws -> ProcessResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = environment ?? cliEnvironment
        if let currentDirectory { process.currentDirectoryURL = currentDirectory }

        // stdin comes from a temp file rather than a pipe: a child that exits early can
        // then never SIGPIPE us mid-write.
        var stdinFile: URL?
        if let stdin {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("qullaq-stdin-\(UUID().uuidString)")
            try stdin.write(to: url, options: .atomic)
            stdinFile = url
            process.standardInput = try FileHandle(forReadingFrom: url)
        } else {
            process.standardInput = FileHandle.nullDevice
        }
        defer {
            if let stdinFile { try? FileManager.default.removeItem(at: stdinFile) }
        }

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        try process.run()

        let box = OutputBox()
        let drained = DispatchGroup()
        drained.enter()
        DispatchQueue.global(qos: .utility).async {
            box.stdout = outPipe.fileHandleForReading.readDataToEndOfFile()
            drained.leave()
        }
        drained.enter()
        DispatchQueue.global(qos: .utility).async {
            box.stderr = errPipe.fileHandleForReading.readDataToEndOfFile()
            drained.leave()
        }

        var timedOut = false
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            timedOut = true
            process.terminate()
            if exited.wait(timeout: .now() + 5) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 2)
            }
        }
        _ = drained.wait(timeout: .now() + 5)

        return ProcessResult(
            status: process.isRunning ? -1 : process.terminationStatus,
            stdout: box.stdout,
            stderr: box.stderr,
            timedOut: timedOut
        )
    }

    /// Finds an executable: known install paths first, then the user's login shell.
    static func resolveExecutable(named name: String, knownPaths: [String]) async -> String? {
        let fm = FileManager.default
        for path in knownPaths where fm.isExecutableFile(atPath: path) {
            return path
        }
        // A login + interactive shell picks up PATH from .zprofile/.zshrc (nvm, asdf, …).
        let shell = ProcessInfo.processInfo.environment["SHELL"].flatMap { $0.isEmpty ? nil : $0 } ?? "/bin/zsh"
        for args in [["-lc", "command -v \(name)"], ["-lic", "command -v \(name)"]] {
            guard let result = try? await run(executable: shell, arguments: args, timeout: 5),
                  !result.timedOut else { continue }
            let candidate = result.stdoutString
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .last { $0.hasPrefix("/") }
            if let candidate, fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }
}
