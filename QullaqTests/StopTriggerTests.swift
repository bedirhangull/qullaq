//
//  StopTriggerTests.swift
//  QullaqTests
//
//  The stop log must say what ended a recording; Release logs never carry click coordinates.
//

import AppKit
import XCTest
@testable import Qullaq

final class StopTriggerTests: XCTestCase {
    func testEventKinds() {
        XCTAssertEqual(StopTrigger.kind(for: .leftMouseUp), .mouse)
        XCTAssertEqual(StopTrigger.kind(for: .leftMouseDown), .mouse)
        XCTAssertEqual(StopTrigger.kind(for: .keyDown), .keyboard)
        XCTAssertEqual(StopTrigger.kind(for: .flagsChanged), .keyboard)
        XCTAssertEqual(StopTrigger.kind(for: .scrollWheel), .otherEvent)
        XCTAssertEqual(StopTrigger.kind(for: nil), .noEvent)
    }

    func testReleaseMessageHasNoCoordinates() {
        let trigger = StopTrigger(source: "Bitir", kind: .mouse, detail: "window NotchPanel #12 at (300, 40), screen (900, 1080)")
        XCTAssertEqual(trigger.message(includeDetail: false), "Bitir via mouse")
        XCTAssertEqual(trigger.message(includeDetail: true), "Bitir via mouse (window NotchPanel #12 at (300, 40), screen (900, 1080))")
    }

    func testNonUIPaths() {
        XCTAssertEqual(StopTrigger.deepLink("qullaq://debug/stop").message(includeDetail: true), "qullaq://debug/stop via deep link")
        XCTAssertEqual(StopTrigger.autoRecord("micReleased").message(includeDetail: false), "MeetingWatcher via auto-record end")
        XCTAssertEqual(StopTrigger.terminate.kind, .terminate)
    }

    @MainActor
    func testButtonOutsideAnEventHasNoEvent() {
        // Called outside event dispatch (a test, a timer): no current event to blame.
        XCTAssertEqual(StopTrigger.currentEvent(control: "Bitir").kind, NSApp.currentEvent == nil ? .noEvent : StopTrigger.kind(for: NSApp.currentEvent?.type))
    }
}
