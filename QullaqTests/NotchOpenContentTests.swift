//
//  NotchOpenContentTests.swift
//  QullaqTests
//

import XCTest
@testable import Qullaq

@MainActor
final class NotchOpenContentTests: XCTestCase {
    private func open(
        _ requested: NotchContent?,
        reason: NotchOpenReason,
        wasOpened: Bool = false,
        current: NotchContent = .home,
        preferred: NotchContent = .home
    ) -> NotchContent {
        NotchViewModel.content(toOpen: requested, reason: reason, wasOpened: wasOpened, current: current, preferred: preferred)
    }

    func testDeepLinkRequestBeatsPreferredContent() {
        // qullaq://open/history arrives as a .click request; it used to land on home.
        XCTAssertEqual(open(.history, reason: .click), .history)
        XCTAssertEqual(open(.settings, reason: .click, preferred: .live), .settings, "even while recording")
        let id = UUID()
        XCTAssertEqual(open(.session(id), reason: .click, preferred: .home), .session(id))
    }

    func testClickingTheNotchWhileRecordingStillOpensLive() {
        XCTAssertEqual(open(nil, reason: .click, current: .home, preferred: .live), .live)
        XCTAssertEqual(open(nil, reason: .hover, current: .history, preferred: .live), .live)
    }

    func testClickWhileAlreadyOpenKeepsTheScreen() {
        XCTAssertEqual(open(nil, reason: .click, wasOpened: true, current: .history, preferred: .live), .history)
    }

    func testOtherReasonsKeepTheCurrentScreen() {
        XCTAssertEqual(open(nil, reason: .boot, current: .home, preferred: .live), .home)
        XCTAssertEqual(open(nil, reason: .notification, current: .greeting, preferred: .live), .greeting)
    }

    func testOnlyAClickOnTheNotchTakesFocus() {
        XCTAssertTrue(NotchViewModel.takesFocus(reason: .click, byClick: true))
        XCTAssertFalse(NotchViewModel.takesFocus(reason: .hover, byClick: false), "the cursor passing by")
        XCTAssertFalse(NotchViewModel.takesFocus(reason: .hover, byClick: true))
        XCTAssertFalse(NotchViewModel.takesFocus(reason: .click, byClick: false), "a router request (deep link, recorder)")
        XCTAssertFalse(NotchViewModel.takesFocus(reason: .notification, byClick: false))
    }

    func testRouterRequestsWithOtherReasonsAreKept() {
        XCTAssertEqual(open(.greeting, reason: .notification, preferred: .home), .greeting)
        XCTAssertEqual(open(.processing, reason: .click, wasOpened: true, current: .live, preferred: .processing), .processing)
    }
}
