//
//  PipelineProgress.swift
//  Qullaq
//
//  Where the post-meeting pipeline is: the processing screen's three rows and the closed
//  notch's "n/3". The recorder publishes it; nothing reads its progress messages any more.
//

import Foundation

struct PipelineProgress: Equatable {
    enum Step: Int, CaseIterable, Comparable {
        /// Whisper's last audio, the Linear fetch and the transcript cleanup.
        case transcript = 1
        /// Claude extracting tasks and matching them to Linear issues.
        case tasks
        /// Sending the tasks to the team's Notion database.
        case notion

        static func < (lhs: Step, rhs: Step) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    enum StepState: Equatable {
        case pending, running, done, skipped
    }

    private(set) var step: Step = .transcript
    let startedAt: Date
    /// How long step 1 took ("1,2 sn"), once done.
    private(set) var transcriptDuration: TimeInterval?
    /// Tasks Claude found, once step 2 is done.
    private(set) var taskCount: Int?
    private(set) var notionSent = 0
    private(set) var notionTotal: Int?
    /// Automatic sending is off, Notion is not set up, or there was nothing to send.
    private(set) var notionSkipped = false

    init(startedAt: Date) {
        self.startedAt = startedAt
    }

    // MARK: Updates (recorder)

    mutating func finishTranscript(at now: Date) {
        guard step == .transcript else { return }
        transcriptDuration = now.timeIntervalSince(startedAt)
        step = .tasks
    }

    /// Step 2 done. `notionTotal` is the number of tasks to send, nil when nothing will be sent.
    mutating func finishTasks(count: Int, notionTotal: Int?) {
        taskCount = count
        if let notionTotal, notionTotal > 0 {
            self.notionTotal = notionTotal
            step = .notion
        } else {
            notionSkipped = true
            step = .notion
        }
    }

    /// The send finished (pages that already existed are found by "Qullaq Key", not created).
    mutating func finishNotion() {
        guard let notionTotal else { return }
        notionSent = notionTotal
    }

    mutating func notionPageCreated() {
        guard let notionTotal else { return }
        notionSent = min(notionSent + 1, notionTotal)
    }

    // MARK: Reading (screens)

    func state(of row: Step) -> StepState {
        if row < step { return .done }
        if row > step { return .pending }
        if row == .notion {
            if notionSkipped { return .skipped }
            if let notionTotal, notionSent >= notionTotal { return .done }
        }
        return .running
    }

    /// 0…1 for the top progress line: finished steps count whole, the running one 0.4 (as the spec).
    var fraction: Double {
        let done = Step.allCases.filter { [.done, .skipped].contains(state(of: $0)) }.count
        let running = Step.allCases.contains { state(of: $0) == .running } ? 0.4 : 0
        return min(1, (Double(done) + running) / Double(Step.allCases.count))
    }

    /// The right-hand detail of a done row: "1,2 sn", "6 task", "6/6".
    func detail(of row: Step) -> String? {
        switch row {
        case .transcript:
            guard let transcriptDuration, state(of: .transcript) == .done else { return nil }
            return Self.seconds(transcriptDuration)
        case .tasks:
            guard let taskCount, state(of: .tasks) == .done else { return nil }
            return "\(taskCount) task"
        case .notion:
            if notionSkipped { return "Atlandı" }
            guard let notionTotal else { return nil }
            return "\(notionSent)/\(notionTotal)"
        }
    }

    /// "1,2 sn", "48 sn", "2 dk 5 sn" in Turkish number style.
    static func seconds(_ interval: TimeInterval) -> String {
        if interval < 10 {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "tr_TR")
            formatter.minimumFractionDigits = 1
            formatter.maximumFractionDigits = 1
            return "\(formatter.string(from: NSNumber(value: interval)) ?? "\(interval)") sn"
        }
        let total = Int(interval.rounded())
        if total < 60 { return "\(total) sn" }
        return total % 60 == 0 ? "\(total / 60) dk" : "\(total / 60) dk \(total % 60) sn"
    }
}
