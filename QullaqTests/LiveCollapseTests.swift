import XCTest
@testable import Qullaq

final class LiveCollapseTests: XCTestCase {
    func testLivePanelFoldsBackThreeSecondsAfterOpeningWhileRecording() {
        XCTAssertEqual(LiveCollapse.delay(for: .opened, isRecording: true, content: .live, cursorInside: false), 3)
    }

    func testLivePanelFoldsBackOneSecondAfterTheCursorLeaves() {
        XCTAssertEqual(LiveCollapse.delay(for: .cursorLeft, isRecording: true, content: .live, cursorInside: false), 1)
    }

    func testPanelUnderTheCursorWaitsForTheCursorToLeave() {
        XCTAssertNil(LiveCollapse.delay(for: .opened, isRecording: true, content: .live, cursorInside: true))
        XCTAssertFalse(LiveCollapse.shouldCollapse(isOpened: true, isRecording: true, content: .live, cursorInside: true))
    }

    func testNothingFoldsBackWithoutARecording() {
        XCTAssertNil(LiveCollapse.delay(for: .opened, isRecording: false, content: .live, cursorInside: false))
        XCTAssertNil(LiveCollapse.delay(for: .cursorLeft, isRecording: false, content: .live, cursorInside: false))
        XCTAssertFalse(LiveCollapse.shouldCollapse(isOpened: true, isRecording: false, content: .live, cursorInside: false))
    }

    func testOtherScreensOpenedDuringARecordingStayOpen() {
        for content: NotchContent in [.home, .history, .settings, .processing, .setup] {
            XCTAssertNil(LiveCollapse.delay(for: .cursorLeft, isRecording: true, content: content, cursorInside: false), "\(content)")
        }
    }

    func testTimerFiringAfterTheRecordingEndedOrThePanelClosedDoesNothing() {
        XCTAssertFalse(LiveCollapse.shouldCollapse(isOpened: false, isRecording: true, content: .live, cursorInside: false))
        XCTAssertFalse(LiveCollapse.shouldCollapse(isOpened: true, isRecording: true, content: .processing, cursorInside: false))
        XCTAssertTrue(LiveCollapse.shouldCollapse(isOpened: true, isRecording: true, content: .live, cursorInside: false))
    }

    func testHoverOpensAfterALongerRestWhileRecording() {
        XCTAssertEqual(LiveCollapse.hoverOpenDelay(isRecording: false), 0.7)
        XCTAssertEqual(LiveCollapse.hoverOpenDelay(isRecording: true), 1.2)
        XCTAssertGreaterThan(LiveCollapse.hoverOpenDelay(isRecording: true), LiveCollapse.hoverOpenDelay(isRecording: false))
    }
}
