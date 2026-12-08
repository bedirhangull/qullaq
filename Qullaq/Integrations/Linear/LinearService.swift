//
//  LinearService.swift
//  Qullaq
//
//  Linear connection (OAuth with PKCE or a personal API key) and the few calls
//  Qullaq needs: the user's open issues, attendees' open issues, comment, create.
//

import AppKit
import Foundation

@MainActor
final class LinearService: ObservableObject {
    enum AuthState: Equatable {
        case disconnected
        case connecting
        case connected(LinearViewer)
        case failed(String)
    }

    @Published private(set) var authState: AuthState = .disconnected
    @Published private(set) var teams: [LinearTeam] = []

    private let settings = AppSettings.shared
    private var refreshTask: Task<String, Error>?

    init() {}

    var isConnected: Bool {
        if case .connected = authState { return true }
        return false
    }

    var viewer: LinearViewer? {
        if case .connected(let viewer) = authState { return viewer }
        return nil
    }

    /// True when a token or key is stored, even if the last check failed (e.g. offline).
    var hasCredentials: Bool {
        Keychain.get(.linearAccessToken) != nil || Keychain.get(.linearPersonalKey) != nil
    }

    /// "OAuth" or "API anahtarı" for the settings screen.
    var connectionMethodLabel: String? {
        if Keychain.get(.linearAccessToken) != nil { return "OAuth" }
        if Keychain.get(.linearPersonalKey) != nil { return "API anahtarı" }
        return nil
    }

    // MARK: - Connect

    func restore() {
        guard hasCredentials else {
            authState = .disconnected
            return
        }
        authState = .connecting
        Task { await verify() }
    }

    func connectWithOAuth() async {
        let clientID = settings.linearClientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clientID.isEmpty else {
            authState = .failed(LinearError.missingClientID.localizedDescription)
            return
        }
        authState = .connecting

        let pkce = PKCE()
        let state = PKCE.randomState()
        let authorizeURL = LinearOAuth.authorizationURL(clientID: clientID, pkce: pkce, state: state)
        let server = OAuthLoopbackServer()

        do {
            let params = try await server.waitForCallback(timeout: LinearOAuthConfig.timeout) {
                DispatchQueue.main.async { NSWorkspace.shared.open(authorizeURL) }
            }
            if let error = params["error"] {
                let detail = params["error_description"] ?? error
                throw LinearError.oauth(error == "access_denied" ? "Linear erişim izni verilmedi." : "Linear girişi başarısız: \(detail)")
            }
            guard params["state"] == state else {
                throw LinearError.oauth("Güvenlik doğrulaması (state) eşleşmedi. Tekrar dene.")
            }
            guard let code = params["code"], !code.isEmpty else {
                throw LinearError.oauth("Linear yetkilendirme kodu gelmedi.")
            }
            let token = try await LinearOAuth.exchangeCode(
                code,
                clientID: clientID,
                clientSecret: Keychain.get(.linearClientSecret),
                verifier: pkce.verifier
            )
            store(token)
            Keychain.set(nil, for: .linearPersonalKey)
            await verify()
        } catch is CancellationError {
            authState = hasCredentials ? authState : .disconnected
        } catch {
            authState = .failed(error.localizedDescription)
        }
    }

    func connectWithPersonalKey(_ key: String) async {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            authState = .failed("API anahtarı boş.")
            return
        }
        authState = .connecting
        do {
            let (viewer, teams) = try await fetchViewer(authorization: trimmed)
            Keychain.set(trimmed, for: .linearPersonalKey)
            clearOAuthTokens()
            self.teams = teams
            authState = .connected(viewer)
        } catch {
            authState = .failed(error.localizedDescription)
        }
    }

    func disconnect() {
        clearOAuthTokens()
        Keychain.set(nil, for: .linearPersonalKey)
        teams = []
        authState = .disconnected
    }

    // MARK: - Data

    func fetchCandidateIssues(attendeeEmails: [String]) async throws -> [LinearIssue] {
        let client = LinearGraphQLClient(authorization: try await authorizationHeader())
        let assigned = try await client.request(
            LinearQueries.assignedIssues,
            variables: ["first": 50],
            as: LinearAssignedResponse.self
        ).viewer.assignedIssues.nodes.map(\.issue)

        var result = assigned
        let emails = Array(Set(attendeeEmails
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { $0.contains("@") }
            .filter { $0 != viewer?.email?.lowercased() }))
            .sorted()

        if settings.includeAttendeeIssues, !emails.isEmpty {
            do {
                let others = try await client.request(
                    LinearQueries.attendeeIssues,
                    variables: ["emails": emails, "first": 50],
                    as: LinearIssuesResponse.self
                ).issues.nodes.map(\.issue)
                result.append(contentsOf: others)
            } catch LinearError.unauthorized {
                throw LinearError.unauthorized
            } catch {
                // Attendee issues are a bonus; the user's own issues are enough to continue.
            }
        }
        return Self.dedupe(result)
    }

    nonisolated static func dedupe(_ issues: [LinearIssue]) -> [LinearIssue] {
        var seen = Set<String>()
        return issues.filter { seen.insert($0.id).inserted }
    }

    func postComment(issueId: String, body: String) async throws -> String? {
        let client = LinearGraphQLClient(authorization: try await authorizationHeader())
        let response = try await client.request(
            LinearQueries.commentCreate,
            variables: ["issueId": issueId, "body": body],
            as: LinearCommentResponse.self
        )
        guard response.commentCreate.success else {
            throw LinearError.graphQL("Yorum eklenemedi.")
        }
        return response.commentCreate.comment?.url
    }

    func createIssue(teamId: String, title: String, description: String) async throws -> (identifier: String, url: String) {
        let client = LinearGraphQLClient(authorization: try await authorizationHeader())
        let response = try await client.request(
            LinearQueries.issueCreate,
            variables: ["teamId": teamId, "title": title, "description": description],
            as: LinearIssueCreateResponse.self
        )
        guard response.issueCreate.success, let issue = response.issueCreate.issue else {
            throw LinearError.graphQL("Görev oluşturulamadı.")
        }
        return (issue.identifier, issue.url)
    }

    // MARK: - Private

    /// An authorized client for the task sender (team directory, issue lookup, create, comment).
    /// Refreshes an expired OAuth token first.
    func authorizedClient() async throws -> LinearGraphQLClient {
        LinearGraphQLClient(authorization: try await authorizationHeader())
    }

    private func verify() async {
        do {
            let (viewer, teams) = try await fetchViewer(authorization: try await authorizationHeader())
            self.teams = teams
            authState = .connected(viewer)
        } catch LinearError.unauthorized {
            authState = .failed(LinearError.unauthorized.localizedDescription)
        } catch {
            authState = .failed(error.localizedDescription)
        }
    }

    private func fetchViewer(authorization: String) async throws -> (LinearViewer, [LinearTeam]) {
        let client = LinearGraphQLClient(authorization: authorization)
        let response = try await client.request(LinearQueries.viewer, as: LinearViewerResponse.self)
        let viewer = LinearViewer(
            id: response.viewer.id,
            name: response.viewer.displayName.flatMap { $0.isEmpty ? nil : $0 } ?? response.viewer.name,
            email: response.viewer.email,
            organizationName: response.viewer.organization?.name
        )
        let teams = response.teams.nodes
            .map { LinearTeam(id: $0.id, key: $0.key, name: $0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return (viewer, teams)
    }

    /// Authorization header value, refreshing an expiring OAuth token first.
    private func authorizationHeader() async throws -> String {
        if let token = Keychain.get(.linearAccessToken) {
            if let expiry = Keychain.get(.linearTokenExpiry).flatMap(Double.init),
               Date(timeIntervalSince1970: expiry) < Date().addingTimeInterval(60),
               Keychain.get(.linearRefreshToken) != nil {
                return "Bearer \(try await refreshAccessToken())"
            }
            return "Bearer \(token)"
        }
        if let key = Keychain.get(.linearPersonalKey) {
            return key
        }
        throw LinearError.notConnected
    }

    private func refreshAccessToken() async throws -> String {
        if let refreshTask { return try await refreshTask.value }
        let task = Task<String, Error> { @MainActor in
            guard let refreshToken = Keychain.get(.linearRefreshToken) else { throw LinearError.unauthorized }
            let clientID = settings.linearClientID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clientID.isEmpty else { throw LinearError.missingClientID }
            do {
                let token = try await LinearOAuth.refresh(refreshToken, clientID: clientID, clientSecret: Keychain.get(.linearClientSecret))
                store(token)
                return token.accessToken
            } catch {
                throw LinearError.unauthorized
            }
        }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    private func store(_ token: LinearTokenResponse) {
        Keychain.set(token.accessToken, for: .linearAccessToken)
        if let refresh = token.refreshToken {
            Keychain.set(refresh, for: .linearRefreshToken)
        }
        if let expiresIn = token.expiresIn {
            Keychain.set(String(Date().addingTimeInterval(expiresIn).timeIntervalSince1970), for: .linearTokenExpiry)
        } else {
            Keychain.set(nil, for: .linearTokenExpiry)
        }
    }

    private func clearOAuthTokens() {
        Keychain.set(nil, for: .linearAccessToken)
        Keychain.set(nil, for: .linearRefreshToken)
        Keychain.set(nil, for: .linearTokenExpiry)
    }
}
