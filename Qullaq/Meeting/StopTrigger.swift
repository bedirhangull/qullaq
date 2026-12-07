//
//  StopTrigger.swift
//  Qullaq
//
//  What ended (or cancelled) a recording, for the log. A test recording ended by itself on
//  2026-12-07 17:42:30 with nothing in the log to say why. Release logs only the kind; DEBUG
//  adds where a click landed (window and screen point, the view under it) or which key it was.
//

import AppKit

struct StopTrigger: Equatable {
    enum Kind: String {
        case mouse
        case keyboard
        case otherEvent = "other event"
        case noEvent = "no event"
        case autoRecordEnd = "auto-record end"
        case deepLink = "deep link"
        case terminate = "app quit"
    }

    /// The control or path that called stop / cancel ("Bitir", "Sil", "qullaq://debug/stop").
    let source: String
    let kind: Kind
    /// Coordinates, view, key code: DEBUG only, never in a Release log.
    let detail: String?

    static func kind(for type: NSEvent.EventType?) -> Kind {
        guard let type else { return .noEvent }
        switch type {
        case .leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp:
            return .mouse
        case .keyDown, .keyUp, .flagsChanged:
            return .keyboard
        default:
            return .otherEvent
        }
    }

    /// A button's action: reads the event AppKit is dispatching right now.
    @MainActor
    static func currentEvent(control: String) -> StopTrigger {
        let event = NSApp.currentEvent
        let kind = kind(for: event?.type)
        return StopTrigger(source: control, kind: kind, detail: event.map { describe($0, kind: kind) })
    }

    static func autoRecord(_ decision: String) -> StopTrigger {
        StopTrigger(source: "MeetingWatcher", kind: .autoRecordEnd, detail: decision)
    }

    static func deepLink(_ url: String) -> StopTrigger {
        StopTrigger(source: url, kind: .deepLink, detail: nil)
    }

    static let terminate = StopTrigger(source: "applicationWillTerminate", kind: .terminate, detail: nil)

    func message(includeDetail: Bool) -> String {
        var text = "\(source) via \(kind.rawValue)"
        if includeDetail, let detail { text += " (\(detail))" }
        return text
    }

    /// The log line for this build: details only in DEBUG.
    var logMessage: String {
        #if DEBUG
        return message(includeDetail: true)
        #else
        return message(includeDetail: false)
        #endif
    }

    @MainActor
    private static func describe(_ event: NSEvent, kind: Kind) -> String {
        let window = event.window
        let windowName = window.map { "\(type(of: $0)) #\($0.windowNumber)\($0.isKeyWindow ? " key" : "")" } ?? "no window"
        switch kind {
        case .keyboard:
            return "keyCode \(event.keyCode), window \(windowName)"
        case .mouse:
            let inWindow = event.locationInWindow
            let onScreen = window?.convertPoint(toScreen: inWindow) ?? NSEvent.mouseLocation
            let view = window?.contentView?.hitTest(inWindow).map { String(describing: type(of: $0)) } ?? "none"
            return String(format: "window %@ at (%.0f, %.0f), screen (%.0f, %.0f), view %@, clicks %d",
                          windowName, inWindow.x, inWindow.y, onScreen.x, onScreen.y, view, event.clickCount)
        default:
            return "event type \(event.type.rawValue), window \(windowName)"
        }
    }
}
