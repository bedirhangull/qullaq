import XCTest
@testable import Qullaq

final class TypewriterPaceTests: XCTestCase {
    func testShortSegmentWithTimeToSpareTypesAtTheNaturalPace() {
        // 20 characters, 3 s of budget: 36 cps finishes in 0.56 s.
        XCTAssertEqual(TypewriterPace.charactersPerSecond(remaining: 20, timeLeft: 3, backlog: 0, natural: 36, maximum: 420), 36)
    }

    func testLongSegmentSpeedsUpToFinishInsideItsBudget() {
        // 180 characters in 2.5 s needs 72 cps.
        let rate = TypewriterPace.charactersPerSecond(remaining: 180, timeLeft: 2.5, backlog: 0, natural: 36, maximum: 420)
        XCTAssertEqual(rate, 72, accuracy: 0.001)
        XCTAssertLessThanOrEqual(180 / rate, 2.5)
    }

    func testWaitingSegmentsMultiplyThePace() {
        let alone = TypewriterPace.charactersPerSecond(remaining: 40, timeLeft: 4, backlog: 0, natural: 36, maximum: 420)
        let behindOne = TypewriterPace.charactersPerSecond(remaining: 40, timeLeft: 4, backlog: 1, natural: 36, maximum: 420)
        let behindTwo = TypewriterPace.charactersPerSecond(remaining: 40, timeLeft: 4, backlog: 2, natural: 36, maximum: 420)
        XCTAssertEqual(behindOne, alone * 2, accuracy: 0.001)
        XCTAssertEqual(behindTwo, alone * 3, accuracy: 0.001)
    }

    func testSpentBudgetFinishesWithinAQuarterSecondAndRespectsTheCap() {
        XCTAssertEqual(TypewriterPace.charactersPerSecond(remaining: 30, timeLeft: -1, backlog: 0, natural: 36, maximum: 420), 120, accuracy: 0.001)
        XCTAssertEqual(TypewriterPace.charactersPerSecond(remaining: 500, timeLeft: 0, backlog: 3, natural: 36, maximum: 420), 420)
    }

    func testNothingLeftMeansNoTyping() {
        XCTAssertEqual(TypewriterPace.charactersPerSecond(remaining: 0, timeLeft: 2, backlog: 2), 0)
    }

    func testBudgetIsAShareOfTheAudioWithAFloor() {
        XCTAssertEqual(TypewriterPace.budget(audioDuration: 6, share: 0.7), 4.2, accuracy: 0.001)
        XCTAssertEqual(TypewriterPace.budget(audioDuration: 0.2, share: 0.7), 0.5)
    }

    func testOldestSegmentsAppearAtOnceWhenTooManyPileUp() {
        XCTAssertEqual(TypewriterPace.instantCount(queued: 2, maxQueued: 3), 0)
        XCTAssertEqual(TypewriterPace.instantCount(queued: 3, maxQueued: 3), 0)
        XCTAssertEqual(TypewriterPace.instantCount(queued: 5, maxQueued: 3), 2)
    }

    /// A realistic run: 8 s chunks of ~110 characters arriving every ~8 s are typed well before
    /// the next one; the time it takes stays under the share of the audio.
    func testTypicalLiveSegmentFinishesBeforeTheNextArrives() {
        let total = 110
        let budget = TypewriterPace.budget(audioDuration: 8)
        var revealed = 0.0
        var elapsed = 0.0
        let step = 1.0 / 60
        while revealed < Double(total) {
            let rate = TypewriterPace.charactersPerSecond(remaining: total - Int(revealed), timeLeft: budget - elapsed, backlog: 0)
            revealed += rate * step
            elapsed += step
        }
        XCTAssertLessThan(elapsed, 8 * 0.7 + step)
        XCTAssertGreaterThan(elapsed, 2.5, "not instant: ~36 cps reads as typing")
    }
}
