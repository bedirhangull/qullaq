//
//  LinearClient.swift
//  Qullaq
//
//  Minimal GraphQL client for api.linear.app.
//

import Foundation

enum LinearError: LocalizedError, Equatable {
    case notConnected
    case missingClientID
    case unauthorized
    case oauth(String)
    case graphQL(String)
    case http(Int)
    case network(String)
    case decoding(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Linear bağlı değil."
        case .missingClientID: return "Linear OAuth için Client ID gerekli. linear.app/settings/api/applications adresinde bir uygulama oluştur, yönlendirme adresine http://localhost:53682/callback yaz ve Client ID'yi ayarlara gir. Ya da kişisel API anahtarı kullan."
        case .unauthorized: return "Linear oturumu geçersiz ya da süresi dolmuş. Yeniden bağlan."
        case .oauth(let message): return message
        case .graphQL(let message): return "Linear hatası: \(message)"
        case .http(let status): return "Linear isteği başarısız (\(status))."
        case .network(let message): return "Linear'a ulaşılamadı: \(message)"
        case .decoding(let message): return "Linear yanıtı okunamadı: \(message)"
        }
    }
}

struct LinearGraphQLClient: Sendable {
    static let endpoint = URL(string: "https://api.linear.app/graphql")!

    /// "Bearer <oauth token>" or a bare personal API key.
    let authorization: String
    /// Injected in tests (URLProtocol stub): tests never reach api.linear.app.
    var session: URLSession = .shared
    #if DEBUG
    /// DEBUG "Linear kuru deneme": a mutation throws here, before any request is made.
    var readOnly = false
    #endif

    private struct Envelope<T: Decodable>: Decodable {
        var data: T?
        var errors: [GraphQLErrorItem]?
    }

    private struct GraphQLErrorItem: Decodable {
        var message: String
        var extensions: Extensions?
        struct Extensions: Decodable {
            var type: String?
            var code: String?
        }
    }

    func request<T: Decodable>(_ query: String, variables: [String: Any] = [:], as type: T.Type) async throws -> T {
        #if DEBUG
        if readOnly, query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("mutation") {
            throw LinearError.graphQL("Kuru deneme: yazma isteği engellendi.")
        }
        #endif
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw LinearError.network(error.localizedDescription)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw LinearError.unauthorized }

        let envelope: Envelope<T>
        do {
            envelope = try JSONDecoder().decode(Envelope<T>.self, from: data)
        } catch {
            if !(200..<300).contains(status) { throw LinearError.http(status) }
            throw LinearError.decoding(error.localizedDescription)
        }
        if let errors = envelope.errors, !errors.isEmpty {
            let isAuth = errors.contains {
                ($0.extensions?.type ?? "").lowercased().contains("authentication")
                    || ($0.extensions?.code ?? "").uppercased() == "AUTHENTICATION_ERROR"
                    || $0.message.lowercased().contains("authentication")
            }
            if isAuth { throw LinearError.unauthorized }
            if envelope.data == nil {
                throw LinearError.graphQL(errors.map(\.message).joined(separator: "; "))
            }
        }
        guard let payload = envelope.data else {
            throw LinearError.http(status)
        }
        return payload
    }
}

// MARK: - Queries

enum LinearQueries {
    static let issueFields = """
    fragment QIssue on Issue {
      id
      identifier
      title
      description
      url
      priority
      state { name type }
      team { id key }
      project { name }
      assignee { name displayName }
      labels(first: 10) { nodes { name } }
    }
    """

    static let viewer = """
    query QullaqViewer {
      viewer { id name displayName email organization { name } }
      teams(first: 100) { nodes { id key name } }
    }
    """

    static let assignedIssues = """
    query QullaqAssigned($first: Int!) {
      viewer {
        assignedIssues(first: $first, orderBy: updatedAt, filter: { state: { type: { nin: ["completed", "canceled"] } } }) {
          nodes { ...QIssue }
        }
      }
    }
    """ + "\n" + issueFields

    static let attendeeIssues = """
    query QullaqAttendeeIssues($emails: [String!], $first: Int!) {
      issues(first: $first, orderBy: updatedAt, filter: { assignee: { email: { in: $emails } }, state: { type: { nin: ["completed", "canceled"] } } }) {
        nodes { ...QIssue }
      }
    }
    """ + "\n" + issueFields

    static let commentCreate = """
    mutation QullaqComment($issueId: String!, $body: String!) {
      commentCreate(input: { issueId: $issueId, body: $body }) { success comment { id url } }
    }
    """

    static let issueCreate = """
    mutation QullaqCreateIssue($teamId: String!, $title: String!, $description: String, $assigneeId: String, $labelIds: [String!]) {
      issueCreate(input: { teamId: $teamId, title: $title, description: $description, assigneeId: $assigneeId, labelIds: $labelIds }) { success issue { id identifier url } }
    }
    """

    /// A team's members (for the assignee) and the labels its issues can use: the team's own
    /// and the workspace's (team: null).
    static let teamDirectory = """
    query QullaqTeamDirectory($teamId: String!) {
      team(id: $teamId) {
        id
        members(first: 250) { nodes { id name displayName email active } }
      }
      issueLabels(first: 250, filter: { or: [{ team: { id: { eq: $teamId } } }, { team: { null: true } }] }) {
        nodes { id name }
      }
    }
    """

    /// An issue by identifier ("HRP-684"): its id for commentCreate.
    static let issueLookup = """
    query QullaqIssueLookup($id: String!) {
      issue(id: $id) { id identifier url }
    }
    """
}

// MARK: - Response shapes

struct LinearNodes<T: Decodable>: Decodable {
    var nodes: [T]
}

struct LinearIssueNode: Decodable {
    struct State: Decodable { var name: String?; var type: String? }
    struct Team: Decodable { var id: String?; var key: String? }
    struct Project: Decodable { var name: String? }
    struct Assignee: Decodable { var name: String?; var displayName: String? }
    struct Label: Decodable { var name: String }

    var id: String
    var identifier: String
    var title: String
    var description: String?
    var url: String
    var priority: Double?
    var state: State?
    var team: Team?
    var project: Project?
    var assignee: Assignee?
    var labels: LinearNodes<Label>?

    var issue: LinearIssue {
        LinearIssue(
            id: id,
            identifier: identifier,
            title: title,
            description: description,
            url: url,
            stateName: state?.name,
            stateType: state?.type,
            priority: priority.map { Int($0) },
            teamKey: team?.key,
            teamId: team?.id,
            projectName: project?.name,
            assigneeName: assignee?.name ?? assignee?.displayName,
            labels: labels?.nodes.map(\.name) ?? []
        )
    }
}

struct LinearViewerResponse: Decodable {
    struct Viewer: Decodable {
        struct Organization: Decodable { var name: String? }
        var id: String
        var name: String
        var displayName: String?
        var email: String?
        var organization: Organization?
    }
    struct Team: Decodable { var id: String; var key: String; var name: String }

    var viewer: Viewer
    var teams: LinearNodes<Team>
}

struct LinearAssignedResponse: Decodable {
    struct Viewer: Decodable { var assignedIssues: LinearNodes<LinearIssueNode> }
    var viewer: Viewer
}

struct LinearIssuesResponse: Decodable {
    var issues: LinearNodes<LinearIssueNode>
}

struct LinearCommentResponse: Decodable {
    struct Payload: Decodable {
        struct Comment: Decodable { var id: String; var url: String? }
        var success: Bool
        var comment: Comment?
    }
    var commentCreate: Payload
}

struct LinearTeamDirectoryResponse: Decodable {
    struct Team: Decodable {
        var id: String
        var members: LinearNodes<LinearMember>
    }
    var team: Team
    var issueLabels: LinearNodes<LinearLabel>
}

struct LinearIssueLookupResponse: Decodable {
    struct Issue: Decodable { var id: String; var identifier: String; var url: String }
    var issue: Issue
}

struct LinearIssueCreateResponse: Decodable {
    struct Payload: Decodable {
        struct Issue: Decodable { var id: String; var identifier: String; var url: String }
        var success: Bool
        var issue: Issue?
    }
    var issueCreate: Payload
}

// MARK: - Calls used to send meeting tasks

extension LinearGraphQLClient {
    func teamDirectory(teamId: String) async throws -> LinearTeamDirectory {
        let response = try await request(LinearQueries.teamDirectory, variables: ["teamId": teamId], as: LinearTeamDirectoryResponse.self)
        return LinearTeamDirectory(
            teamId: response.team.id,
            members: response.team.members.nodes.filter { $0.active != false },
            labels: response.issueLabels.nodes
        )
    }

    /// The issue's id and URL for an identifier such as "HRP-684".
    func issueReference(identifier: String) async throws -> (id: String, url: String) {
        let response = try await request(LinearQueries.issueLookup, variables: ["id": identifier], as: LinearIssueLookupResponse.self)
        return (response.issue.id, response.issue.url)
    }

    func createIssue(teamId: String, title: String, description: String, assigneeId: String?, labelIds: [String]) async throws -> LinearCreatedIssue {
        var variables: [String: Any] = ["teamId": teamId, "title": title, "description": description]
        if let assigneeId { variables["assigneeId"] = assigneeId }
        if !labelIds.isEmpty { variables["labelIds"] = labelIds }
        let response = try await request(LinearQueries.issueCreate, variables: variables, as: LinearIssueCreateResponse.self)
        guard response.issueCreate.success, let issue = response.issueCreate.issue else {
            throw LinearError.graphQL("Görev oluşturulamadı.")
        }
        return LinearCreatedIssue(id: issue.id, identifier: issue.identifier, url: issue.url)
    }

    func createComment(issueId: String, body: String) async throws -> LinearCreatedComment {
        let response = try await request(LinearQueries.commentCreate, variables: ["issueId": issueId, "body": body], as: LinearCommentResponse.self)
        guard response.commentCreate.success, let comment = response.commentCreate.comment else {
            throw LinearError.graphQL("Yorum eklenemedi.")
        }
        return LinearCreatedComment(id: comment.id, url: comment.url)
    }
}
