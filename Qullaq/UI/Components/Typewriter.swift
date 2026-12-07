//
//  Typewriter.swift
//  Qullaq
//
//  New live transcript segments are typed out letter by letter. The pace adapts: natural when
//  segments are sparse, fast enough to finish before the next one usually arrives, faster again
//  while segments wait behind it, and the oldest ones appear at once when too many pile up.
//  Only the live screen uses it; session detail and history show text at once. Reduce Motion:
//  no typing, the line just fades in (LiveTranscriptLine).
//

import Combine
import Foundation

/// The pace rules, pure so they are unit-tested.
enum TypewriterPace {
    /// Characters per second for the segment being typed.
    /// - remaining: characters still hidden.
    /// - timeLeft: what is left of its budget (a share of its audio length).
    /// - backlog: segments waiting behind it.
    static func charactersPerSecond(
        remaining: Int,
        timeLeft: TimeInterval,
        backlog: Int,
        natural: Double = QTokens.Motion.typeNatural,
        maximum: Double = QTokens.Motion.typeMax
    ) -> Double {
        guard remaining > 0 else { return 0 }
        // Finish inside the budget; once it is spent, finish within a quarter second.
        let needed = Double(remaining) / max(timeLeft, 0.25)
        let base = max(natural, needed)
        return min(maximum, base * Double(1 + max(0, backlog)))
    }

    /// How long a segment may take: a share of its own audio, at least half a second.
    static func budget(audioDuration: TimeInterval, share: Double = QTokens.Motion.typeBudgetShare) -> TimeInterval {
        max(0.5, audioDuration * share)
    }

    /// How many of the oldest queued segments appear at once, leaving `maxQueued` to type.
    static func instantCount(queued: Int, maxQueued: Int = QTokens.Motion.typeMaxQueued) -> Int {
        max(0, queued - maxQueued)
    }
}

/// Which characters of each new segment are visible. Owned by the live view (a StateObject), so
/// segments already there when the view appears, e.g. after the collapsed panel opens again,
/// show in full.
@MainActor
final class TypewriterState: ObservableObject {
    private struct Job {
        let id: UUID
        let total: Int
        let budget: TimeInterval
        var revealed: Double = 0
        var elapsed: TimeInterval = 0
    }

    /// Visible character count for segments still typing; a segment not in here shows in full.
    @Published private(set) var visible: [UUID: Int] = [:]
    private var queue: [Job] = []
    private var known: Set<UUID> = []
    private var clock: AnyCancellable?

    var isTyping: Bool { !queue.isEmpty }

    /// Segments present when the view appears show in full.
    func start(with segments: [TranscriptSegment]) {
        known = Set(segments.map(\.id))
    }

    /// Queues segments not seen before; drops jobs whose segment went away (echo removal).
    func update(_ segments: [TranscriptSegment], animate: Bool) {
        let ids = Set(segments.map(\.id))
        queue.removeAll { !ids.contains($0.id) }
        for segment in segments where !known.contains(segment.id) {
            known.insert(segment.id)
            guard animate, !segment.text.isEmpty else { continue }
            queue.append(Job(
                id: segment.id,
                total: segment.text.count,
                budget: TypewriterPace.budget(audioDuration: segment.end - segment.start)
            ))
        }
        flushOverflow()
        publish()
        runClock()
    }

    private func flushOverflow() {
        let instant = TypewriterPace.instantCount(queued: queue.count)
        if instant > 0 { queue.removeFirst(instant) }
    }

    private func runClock() {
        if queue.isEmpty {
            clock = nil
        } else if clock == nil {
            clock = Timer.publish(every: QTokens.Motion.typeFrame, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in self?.tick(QTokens.Motion.typeFrame) }
        }
    }

    private func tick(_ step: TimeInterval) {
        guard var job = queue.first else { return runClock() }
        let rate = TypewriterPace.charactersPerSecond(
            remaining: job.total - Int(job.revealed),
            timeLeft: job.budget - job.elapsed,
            backlog: queue.count - 1
        )
        job.elapsed += step
        job.revealed = min(Double(job.total), job.revealed + rate * step)
        if Int(job.revealed) >= job.total {
            queue.removeFirst()
        } else {
            queue[0] = job
        }
        publish()
        runClock()
    }

    private func publish() {
        var next: [UUID: Int] = [:]
        for job in queue { next[job.id] = Int(job.revealed) }
        if next != visible { visible = next }
    }
}
