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
