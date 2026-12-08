//
//  LinearDryRun.swift
//  qullaq
//
//  DEBUG only: "Linear kuru deneme". "Linear'a gönder" works out exactly what each task would
//  write (the same `LinearTaskSender.action` the real send uses, read queries only) and shows
//  it instead of sending. Nothing is written, nothing is marked as sent. Not in Release builds.
//

#if DEBUG
import Foundation

struct LinearDryRunReport: Identifiable, Equatable {
    struct Item: Identifiable, Equatable {
        enum Kind: Equatable {
            case comment(issueIdentifier: String, issueID: String)
            case issue(teamName: String)
        }

        let id = UUID()
        let taskTitle: String
        /// nil when working out the action failed (`error`).
        let kind: Kind?
        let title: String?
        let body: String?
        let assignee: LinearTaskMatching.AssigneeMatch?
        let label: LinearTaskMatching.LabelMatch?
        let error: String?
    }

    let id = UUID()
    let sessionID: UUID
    let createdAt: Date
    let items: [Item]
}

extension LinearTaskSender {
    /// What `send` would write for each task, from read queries only. The client is made
    /// read-only, so even a slip into a mutation throws before reaching the network.
    func dryRun(_ tasks: [MeetingTask], session: MeetingSession, teamName: (String) -> String) async -> LinearDryRunReport {
        var readOnlyClient = client
        readOnlyClient.readOnly = true
        let planner = LinearTaskSender(client: readOnlyClient, teamID: teamID, viewerID: viewerID, myNames: myNames)
        let directory = DirectoryCache()
        var items: [LinearDryRunReport.Item] = []
        for task in tasks where !task.isSentToLinear {
            do {
                switch try await planner.action(for: task, session: session, directory: directory) {
                case let .comment(identifier, issueID, body):
                    items.append(.init(taskTitle: task.title, kind: .comment(issueIdentifier: identifier, issueID: issueID),
                                       title: nil, body: body, assignee: nil, label: nil, error: nil))
                case let .issue(teamID, title, description, assignee, label):
                    items.append(.init(taskTitle: task.title, kind: .issue(teamName: teamName(teamID)),
                                       title: title, body: description, assignee: assignee, label: label, error: nil))
                }
            } catch {
                items.append(.init(taskTitle: task.title, kind: nil, title: nil, body: nil, assignee: nil, label: nil,
                                   error: error.localizedDescription))
            }
        }
        return LinearDryRunReport(sessionID: session.id, createdAt: Date(), items: items)
    }
}

// MARK: - Text (UI in Turkish, log in English)

extension LinearTaskMatching.AssigneeMatch {
    var dryRunText: String {
        switch self {
        case let .matched(member): return member.email.map { "\(member.name) (\($0))" } ?? member.name
        case .noOwner: return "Atanmadı: görevin sorumlusu yok."
        case let .meNotInTeam(owner): return "Atanmadı: sorumlu “\(owner)” sensin ama bağlı Linear kullanıcın bu takımda değil."
        case let .noMember(owner): return "Atanmadı: takımda adı, görünen adı ya da e-postası “\(owner)” olan üye yok."
        case let .ambiguous(owner, count): return "Atanmadı: “\(owner)” takımda \(count) üyeyle eşleşiyor, tahmin edilmez."
        case .noDirectory: return "Atanmadı: takımın üye listesi okunamadı."
        }
    }

    var logText: String {
        switch self {
        case let .matched(member): return "\(member.name) [\(member.id)]"
        case .noOwner: return "none (task has no owner)"
        case let .meNotInTeam(owner): return "none (owner \"\(owner)\" is the user, but the Linear viewer is not in the team)"
        case let .noMember(owner): return "none (no team member named \"\(owner)\")"
        case let .ambiguous(owner, count): return "none (\"\(owner)\" matches \(count) members)"
        case .noDirectory: return "none (team directory could not be read)"
        }
    }
}

extension LinearTaskMatching.LabelMatch {
    var dryRunText: String {
        switch self {
        case let .matched(label): return label.name
        case let .notFound(names): return "Etiket yok: takımda “\(names.joined(separator: "” ya da “"))” adlı etiket bulunamadı (etiket oluşturulmaz)."
        case .noDirectory: return "Etiket yok: takımın etiketleri okunamadı."
        }
    }

    var logText: String {
        switch self {
        case let .matched(label): return "\(label.name) [\(label.id)]"
        case let .notFound(names): return "none (no label named \(names.map { "\"\($0)\"" }.joined(separator: " or ")))"
        case .noDirectory: return "none (team labels could not be read)"
        }
    }
}

extension LinearDryRunReport {
    /// One block per task, for the log.
    var logLines: [String] {
        items.enumerated().map { index, item in
            var lines = ["Linear dry run \(index + 1)/\(items.count): \(item.taskTitle)"]
            switch item.kind {
            case let .comment(identifier, issueID)?:
                lines.append("  action: comment on existing issue \(identifier) [\(issueID)]")
            case let .issue(teamName)?:
                lines.append("  action: new issue in team \(teamName)")
                lines.append("  title: \(item.title ?? "")")
                lines.append("  assignee: \(item.assignee?.logText ?? "-")")
                lines.append("  label: \(item.label?.logText ?? "-")")
            case nil:
                lines.append("  error: \(item.error ?? "unknown")")
            }
            if let body = item.body {
                lines.append("  body:\n" + body.split(separator: "\n", omittingEmptySubsequences: false).map { "    " + $0 }.joined(separator: "\n"))
            }
            return lines.joined(separator: "\n")
        }
    }
}
#endif
