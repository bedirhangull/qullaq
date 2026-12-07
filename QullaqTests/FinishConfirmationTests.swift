import XCTest
@testable import Qullaq

final class FinishConfirmationTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    func testFirstClickArmsAndSecondClickWithinTheWindowFinishes() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 0)
        XCTAssertEqual(confirm.tap(at: t0, kind: .mouse), .arm)
        XCTAssertTrue(confirm.isArmed(at: t0.addingTimeInterval(2.9)))
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(2.9), kind: .mouse), .finish)
        XCTAssertFalse(confirm.isArmed(at: t0.addingTimeInterval(2.9)))
    }

    func testClickAfterTheWindowArmsAgainInsteadOfFinishing() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 0)
        _ = confirm.tap(at: t0, kind: .mouse)
        XCTAssertFalse(confirm.isArmed(at: t0.addingTimeInterval(3)))
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(3.2), kind: .mouse), .arm)
    }

    func testExpiryRevertsOnlyOnceTheWindowHasPassed() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 0)
        XCTAssertFalse(confirm.expire(at: t0), "nothing armed")
        _ = confirm.tap(at: t0, kind: .mouse)
        XCTAssertFalse(confirm.expire(at: t0.addingTimeInterval(1)))
        XCTAssertNotNil(confirm.armedAt)
        XCTAssertTrue(confirm.expire(at: t0.addingTimeInterval(3)))
        XCTAssertNil(confirm.armedAt)
    }

    func testKeyPressesNeverArmOrFinish() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 0)
        XCTAssertEqual(confirm.tap(at: t0, kind: .keyboard), .ignore)
        XCTAssertNil(confirm.armedAt)
        _ = confirm.tap(at: t0, kind: .mouse)
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(1), kind: .keyboard), .ignore)
        XCTAssertTrue(confirm.isArmed(at: t0.addingTimeInterval(1)), "a key press leaves the armed state alone")
    }

    func testOnlyMouseClicksCount() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 0)
        for kind: StopTrigger.Kind in [.noEvent, .otherEvent, .deepLink, .autoRecordEnd, .terminate] {
            XCTAssertEqual(confirm.tap(at: t0, kind: kind), .ignore, kind.rawValue)
        }
    }

    func testResetDisarms() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 0)
        _ = confirm.tap(at: t0, kind: .mouse)
        confirm.reset()
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(1), kind: .mouse), .arm)
    }

    // MARK: - Fast double click (2026-12-07: 0.29 s and 0.59 s apart ended recordings)

    func testSecondClickWithinTheFirstSecondDoesNotFinish() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 1)
        XCTAssertEqual(confirm.tap(at: t0, kind: .mouse), .arm)
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(0.65), kind: .mouse), .ignore)
        XCTAssertEqual(confirm.armedAt, t0, "still armed, the window is not restarted")
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(0.29), kind: .mouse), .ignore)
    }

    func testSecondClickBetweenOneAndThreeSecondsFinishes() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 1)
        _ = confirm.tap(at: t0, kind: .mouse)
        _ = confirm.tap(at: t0.addingTimeInterval(0.65), kind: .mouse)
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(1.5), kind: .mouse), .finish)
    }

    func testThreeSecondsAfterArmingItResets() {
        var confirm = FinishConfirmation(window: 3, minimumGap: 1)
        _ = confirm.tap(at: t0, kind: .mouse)
        XCTAssertTrue(confirm.expire(at: t0.addingTimeInterval(3)))
        XCTAssertFalse(confirm.isArmed(at: t0.addingTimeInterval(3)))
        XCTAssertEqual(confirm.tap(at: t0.addingTimeInterval(3.1), kind: .mouse), .arm)
    }

    func testDefaultWindowComesFromTheTokens() {
        XCTAssertEqual(FinishConfirmation().window, QTokens.Motion.finishConfirmWindow)
        XCTAssertEqual(QTokens.Motion.finishConfirmWindow, 3)
        XCTAssertEqual(FinishConfirmation().minimumGap, 1)
    }
}
