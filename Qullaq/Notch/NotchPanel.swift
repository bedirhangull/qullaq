//
//  NotchPanel.swift
//  Qullaq
//
//  Transparent, non-activating panel over the notch. Adapted from Claude Island
//  (Apache-2.0); see NOTICE.
//

import AppKit
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "Notch")

final class NotchPanel: NSPanel {
    /// True while a recording is starting or running: the panel then never becomes key and drops
    /// every key event, so Space / Return typed while the user works elsewhere can't press "Bitir".
    var keyboardBlocked: () -> Bool = { false }

    /// Whether `sendEvent` drops this event instead of handing it to the panel's controls.
    static func swallows(_ type: NSEvent.EventType, keyboardBlocked: Bool) -> Bool {
        keyboardBlocked && [.keyDown, .keyUp, .flagsChanged].contains(type)
    }

    override init(
        contentRect: NSRect,
        styleMask style: NSWindow.StyleMask,
        backing backingStoreType: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        collectionBehavior = [.fullScreenAuxiliary, .stationary, .canJoinAllSpaces, .ignoresCycle]
        level = .mainMenu + 3
        allowsToolTipsWhenApplicationIsInactive = true
        // Closed: every click goes to the menu bar. Global monitors watch the notch instead.
        ignoresMouseEvents = true
        isReleasedWhenClosed = true
        acceptsMouseMovedEvents = false
    }

    override var canBecomeKey: Bool { !keyboardBlocked() }

    /// Whether a panel that just became key must hand the keyboard back at once. `canBecomeKey`
    /// alone is not enough: AppKit can restore key status to the panel without asking it (seen
    /// 2026-12-07 when a qullaq:// link activated the app while the panel was the last key window).
    static func releasesKey(keyboardBlocked: Bool) -> Bool { keyboardBlocked }

    override func becomeKey() {
        super.becomeKey()
        let blocked = keyboardBlocked()
        logger.info("Panel became key (keyboard blocked: \(blocked), app active: \(NSApp.isActive))")
        if Self.releasesKey(keyboardBlocked: blocked) {
            resignKey()
            if NSApp.isActive { NSApp.deactivate() }
            logger.info("Panel key released: recording (key: \(self.isKeyWindow), app active: \(NSApp.isActive))")
        }
    }

    override func resignKey() {
        super.resignKey()
        logger.info("Panel resigned key")
    }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if Self.swallows(event.type, keyboardBlocked: keyboardBlocked()) {
            if event.type == .keyDown {
                logger.info("Key \(event.keyCode) dropped: recording, the panel takes no keyboard")
            }
            return
        }
        let isClick = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp].contains(event.type)
        if isClick, let contentView, contentView.hitTest(event.locationInWindow) == nil {
            // Nothing of ours under the cursor: hand the click to whatever is behind.
            let screenLocation = convertPoint(toScreen: event.locationInWindow)
            ignoresMouseEvents = true
            DispatchQueue.main.async { [weak self] in
                self?.repost(event, at: screenLocation)
            }
            return
        }
        super.sendEvent(event)
    }

    private func repost(_ event: NSEvent, at screenLocation: NSPoint) {
        guard let primary = NSScreen.screens.first else { return }
        let point = CGPoint(x: screenLocation.x, y: primary.frame.height - screenLocation.y)
        let type: CGEventType
        switch event.type {
        case .leftMouseDown: type = .leftMouseDown
        case .leftMouseUp: type = .leftMouseUp
        case .rightMouseDown: type = .rightMouseDown
        case .rightMouseUp: type = .rightMouseUp
        default: return
        }
        let button: CGMouseButton = (event.type == .rightMouseDown || event.type == .rightMouseUp) ? .right : .left
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)?
            .post(tap: .cghidEventTap)
    }
}
