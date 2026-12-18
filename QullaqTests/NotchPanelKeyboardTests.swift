//
//  NotchPanelKeyboardTests.swift
//  QullaqTests
//

import AppKit
import XCTest
@testable import Qullaq

@MainActor
final class NotchPanelKeyboardTests: XCTestCase {
    func testKeysAreDroppedWhileRecording() {
        for type in [NSEvent.EventType.keyDown, .keyUp, .flagsChanged] {
            XCTAssertTrue(NotchPanel.swallows(type, keyboardBlocked: true), "\(type.rawValue)")
            XCTAssertFalse(NotchPanel.swallows(type, keyboardBlocked: false), "typing in settings works when idle")
        }
    }

    func testClicksStillReachThePanelWhileRecording() {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp, .mouseMoved, .scrollWheel] {
            XCTAssertFalse(NotchPanel.swallows(type, keyboardBlocked: true), "\(type.rawValue)")
        }
    }

    func testPanelCannotBecomeKeyWhileRecording() {
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [], backing: .buffered, defer: true)
        var recording = true
        panel.keyboardBlocked = { recording }
        XCTAssertFalse(panel.canBecomeKey)
        // A Space / Return sent while recording never reaches a control.
        let space = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                                     context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!
        XCTAssertTrue(NotchPanel.swallows(space.type, keyboardBlocked: panel.keyboardBlocked()))
        recording = false
        XCTAssertTrue(panel.canBecomeKey)
    }

    func testPanelHandsKeyBackIfMadeKeyWhileRecording() {
        XCTAssertTrue(NotchPanel.releasesKey(keyboardBlocked: true), "AppKit restoring key during a recording is undone")
        XCTAssertFalse(NotchPanel.releasesKey(keyboardBlocked: false), "settings keep the keyboard when idle")
    }
}
