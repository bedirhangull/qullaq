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
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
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
    mutation QullaqCreateIssue($teamId: String!, $title: String!, $description: String) {
      issueCreate(input: { teamId: $teamId, title: $title, description: $description }) { success issue { id identifier url } }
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

struct LinearIssueCreateResponse: Decodable {
    struct Payload: Decodable {
        struct Issue: Decodable { var id: String; var identifier: String; var url: String }
        var success: Bool
        var issue: Issue?
    }
    var issueCreate: Payload
}
