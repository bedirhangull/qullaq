//
//  EventMonitors.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import Combine

/// Wraps a global + local NSEvent monitor pair.
final class EventMonitor {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private let mask: NSEvent.EventTypeMask
    private let handler: (NSEvent) -> Void

    init(mask: NSEvent.EventTypeMask, handler: @escaping (NSEvent) -> Void) {
        self.mask = mask
        self.handler = handler
    }

    deinit { stop() }

    func start() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handler(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handler(event)
            return event
        }
    }

    func stop() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
    }
}

/// Mouse position and clicks anywhere on screen, so the panel can stay click-through when closed.
final class EventMonitors {
    static let shared = EventMonitors()

    let mouseLocation = CurrentValueSubject<CGPoint, Never>(.zero)
    let mouseDown = PassthroughSubject<NSEvent, Never>()

    private var monitors: [EventMonitor] = []

    private init() {
        let move = EventMonitor(mask: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.mouseLocation.send(NSEvent.mouseLocation)
        }
        let down = EventMonitor(mask: .leftMouseDown) { [weak self] event in
            self?.mouseDown.send(event)
        }
        monitors = [move, down]
        monitors.forEach { $0.start() }
    }
}
