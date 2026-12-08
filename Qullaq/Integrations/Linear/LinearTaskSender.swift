//
//  LinearTaskSender.swift
//  qullaq
//
//  "Linear'a gönder" for meeting tasks, one explicit click. A task matched to an existing issue
//  becomes a comment on it; any other task becomes a new issue in the chosen team, assigned
//  only on an exact owner match and labelled only with an existing label named like its
//  category. Tasks already sent are skipped, so a repeated click never writes twice.
//

import Foundation

struct LinearTaskSender {
    enum Outcome: Equatable {
        case comment(issueID: String, LinearCreatedComment)
        case issue(LinearCreatedIssue)
    }

    let client: LinearGraphQLClient
    /// Team for new issues; nil is fine when every task is matched.
    let teamID: String?
    let viewerID: String?
    let myNames: [String]

    /// The tasks that would be sent: selected (by title) and not yet sent.
    static func pending(_ tasks: [MeetingTask], titles: Set<String>) -> [MeetingTask] {
        tasks.filter { titles.contains($0.title) && !$0.isSentToLinear }
    }

    /// Whether any of these tasks needs a team (i.e. becomes a new issue).
    static func needsTeam(_ tasks: [MeetingTask]) -> Bool {
        tasks.contains { $0.linearIssueIdentifier?.isEmpty ?? true }
    }

    /// What sending one task does, worked out with read queries only (issue lookup, team
    /// directory). `send` performs it; the DEBUG dry run only shows it.
    enum Action {
        case comment(issueIdentifier: String, issueID: String, body: String)
        case issue(teamID: String, title: String, description: String, assignee: LinearTaskMatching.AssigneeMatch, label: LinearTaskMatching.LabelMatch)
    }

    /// Team directory, loaded once per send and only when a task becomes a new issue.
    final class DirectoryCache {
        private(set) var loaded = false
        private(set) var directory: LinearTeamDirectory?
        func get(_ load: () async throws -> LinearTeamDirectory) async -> LinearTeamDirectory? {
            if !loaded {
                loaded = true
                // Assignee and label are extras: without the directory the issue is still
                // created, just unassigned and unlabelled.
                directory = try? await load()
            }
            return directory
        }
    }

    /// The action for one task. Never writes.
    func action(for task: MeetingTask, session: MeetingSession, directory: DirectoryCache) async throws -> Action {
        if let identifier = task.linearIssueIdentifier, !identifier.isEmpty {
            let issueID = try await issueID(for: identifier, session: session)
            return .comment(issueIdentifier: identifier, issueID: issueID, body: LinearCommentFormatter.taskComment(for: task, session: session))
        }
        guard let teamID else { throw LinearError.graphQL("Önce bir Linear takımı seç.") }
        let directory = await directory.get { try await client.teamDirectory(teamId: teamID) }
        let assignee: LinearTaskMatching.AssigneeMatch = directory.map {
            LinearTaskMatching.assignee(owner: task.owner, members: $0.members, viewerID: viewerID, myNames: myNames)
        } ?? .noDirectory
        let label: LinearTaskMatching.LabelMatch = directory.map { LinearTaskMatching.label(for: task.category, labels: $0.labels) } ?? .noDirectory
        return .issue(
            teamID: teamID,
            title: task.title,
            description: LinearCommentFormatter.taskIssueDescription(for: task, session: session),
            assignee: assignee,
            label: label
        )
    }

    /// Sends each task in order. `onSent`/`onFailed` run per task, so one failure doesn't stop
    /// the rest and every success is stored right away.
    @MainActor
    func send(
        _ tasks: [MeetingTask],
        session: MeetingSession,
        onStart: (String) -> Void,
        onSent: (String, Outcome) -> Void,
        onFailed: (String, Error) -> Void
    ) async {
        let directory = DirectoryCache()
        for task in tasks where !task.isSentToLinear {
            onStart(task.title)
            do {
                switch try await action(for: task, session: session, directory: directory) {
                case let .comment(_, issueID, body):
                    let comment = try await client.createComment(issueId: issueID, body: body)
                    onSent(task.title, .comment(issueID: issueID, comment))
                case let .issue(teamID, title, description, assignee, label):
                    let issue = try await client.createIssue(
                        teamId: teamID,
                        title: title,
                        description: description,
                        assigneeId: assignee.id,
                        labelIds: label.id.map { [$0] } ?? []
                    )
                    onSent(task.title, .issue(issue))
                }
            } catch {
                onFailed(task.title, error)
            }
        }
    }

    private func issueID(for identifier: String, session: MeetingSession) async throws -> String {
        if let context = session.analysis?.taskContexts.first(where: { $0.issueIdentifier.caseInsensitiveCompare(identifier) == .orderedSame }),
           !context.issueId.isEmpty {
            return context.issueId
        }
        return try await client.issueReference(identifier: identifier).id
    }
}

extension MeetingTask {
    /// Stores a successful send on the task.
    mutating func apply(_ outcome: LinearTaskSender.Outcome, at date: Date = Date()) {
        switch outcome {
        case let .comment(_, comment):
            linearCommentID = comment.id
            linearCommentURL = comment.url ?? linearIssueURL
        case let .issue(issue):
            linearIssueID = issue.id
            linearCreatedIssueIdentifier = issue.identifier
            linearCreatedIssueURL = issue.url
        }
        linearSentAt = date
    }

    /// Where the sent task can be opened in Linear.
    var linearSentURL: String? {
        linearCreatedIssueURL ?? linearCommentURL ?? (linearCommentID != nil ? linearIssueURL : nil)
    }
}

enum LinearTaskSendState: Equatable, Sendable {
    case sending
    case failed(String)
}
