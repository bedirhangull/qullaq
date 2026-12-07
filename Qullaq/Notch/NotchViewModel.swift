//
//  NotchViewModel.swift
//  Qullaq
//
//  Open/close state machine for the notch panel. Mouse handling adapted from
//  Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import Combine
import OSLog
import SwiftUI

private let logger = Logger(subsystem: "com.qullaq.app", category: "Notch")

enum NotchStatus: Equatable {
    case closed
    case opened
}

enum NotchOpenReason: Equatable {
    case click
    case hover
    case notification
    case boot
    case unknown
}

/// What the opened panel shows.
enum NotchContent: Hashable {
    /// "Selam 👋" card when a meeting or the microphone is detected.
    case greeting
    /// Auto-record countdown for a calendar meeting that just started.
    case autoStart
    case home
    /// Setup checklist: Claude, Whisper, calendar, Linear, Notion.
    case setup
    case live
    case processing
    case session(UUID)
    case history
    case settings
}

/// Requests from services (recorder, meeting watcher) to the notch, independent of
/// which screen's window currently exists.
@MainActor
final class NotchRouter {
    static let shared = NotchRouter()
    enum Request {
        case open(NotchContent, NotchOpenReason)
        case close
        /// Close only if the panel still shows this screen (the user may have moved on).
        case closeIfShowing(NotchContent)
        case bounce
        /// A recording started: give the keyboard back to the app the user was in.
        case releaseFocus
    }
    let requests = PassthroughSubject<Request, Never>()
    private init() {}

    func open(_ content: NotchContent, reason: NotchOpenReason = .notification) {
        requests.send(.open(content, reason))
    }
    func close() { requests.send(.close) }
    func close(ifShowing content: NotchContent) { requests.send(.closeIfShowing(content)) }
    func bounce() { requests.send(.bounce) }
    func releaseFocus() { requests.send(.releaseFocus) }
}

@MainActor
final class NotchViewModel: ObservableObject {
    @Published var status: NotchStatus = .closed
    @Published var openReason: NotchOpenReason = .unknown
    @Published var content: NotchContent = .home
    @Published var isHovering = false
    @Published var bounceToken = 0
    /// Whether the panel was opened by the user's own click on the notch. Only then may it take
    /// keyboard focus. Hover (the cursor passing by) and opens from the router (recording start,
    /// greeting, auto-record, deep links) never do, so typing elsewhere can't press "Bitir".
    @Published private(set) var openedByClick = false

    /// Whether an open takes keyboard focus: only a click on the notch.
    static func takesFocus(reason: NotchOpenReason, byClick: Bool) -> Bool {
        byClick && reason == .click
    }
    @Published var focusReleaseToken = 0
    /// Extra width of the closed notch while an activity (recording, processing) shows on its sides.
    @Published var closedExpansion: CGFloat = 0

    let geometry: NotchGeometry
    let hasPhysicalNotch: Bool

    var deviceNotchRect: CGRect { geometry.deviceNotchRect }
    var screenRect: CGRect { geometry.screenRect }

    var openedSize: CGSize {
        let size = Self.panelSize(for: content)
        return CGSize(width: min(screenRect.width - 40, size.width), height: size.height)
    }

    /// The spec's panel sizes: 520 pt wide (the welcome card 440), at most 740 pt tall.
    static func panelSize(for content: NotchContent) -> CGSize {
        switch content {
        case .greeting:   return QTokens.Panel.welcome
        case .autoStart:  return QTokens.Panel.autoStart
        case .home:       return QTokens.Panel.home
        case .setup:      return QTokens.Panel.setup
        case .live:       return QTokens.Panel.live
        case .processing: return QTokens.Panel.processing
        case .session:    return QTokens.Panel.detail
        case .history:    return QTokens.Panel.history
        case .settings:   return QTokens.Panel.settings
        }
    }

    private var cancellables = Set<AnyCancellable>()
    private var hoverWork: DispatchWorkItem?
    /// Pending fold-back of the live panel while recording (see `LiveCollapse`).
    private var collapseWork: DispatchWorkItem?

    private var isRecording: Bool { AppEnvironment.shared.recorder.blocksPanelKeyboard }

    init(deviceNotchRect: CGRect, screenRect: CGRect, windowHeight: CGFloat, hasPhysicalNotch: Bool) {
        geometry = NotchGeometry(deviceNotchRect: deviceNotchRect, screenRect: screenRect, windowHeight: windowHeight)
        self.hasPhysicalNotch = hasPhysicalNotch

        EventMonitors.shared.mouseLocation
            .throttle(for: .milliseconds(50), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] in self?.handleMouseMove($0) }
            .store(in: &cancellables)

        EventMonitors.shared.mouseDown
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in self?.handleMouseDown(event) }
            .store(in: &cancellables)

        NotchRouter.shared.requests
            .receive(on: DispatchQueue.main)
            .sink { [weak self] request in
                guard let self else { return }
                switch request {
                case .open(let content, let reason):
                    self.open(reason: reason, requested: content)
                case .close:
                    self.close()
                case .closeIfShowing(let content):
                    if self.content == content { self.close() }
                case .bounce:
                    self.bounceToken += 1
                case .releaseFocus:
                    self.focusReleaseToken += 1
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Mouse

    /// Without a hardware notch the closed panel is hidden (the menu bar item stands in), so it
    /// takes no hover or clicks.
    private func isPointInClosedNotch(_ location: CGPoint) -> Bool {
        hasPhysicalNotch && geometry.isPointInNotch(location, extraWidth: closedExpansion)
    }

    private func handleMouseMove(_ location: CGPoint) {
        let inNotch = isPointInClosedNotch(location)
        let inOpened = status == .opened && geometry.isPointInOpenedPanel(location, size: openedSize)
        let hovering = inNotch || inOpened
        guard hovering != isHovering else { return }
        isHovering = hovering

        hoverWork?.cancel()
        hoverWork = nil

        if status == .opened {
            if hovering { cancelCollapse() } else { scheduleCollapse(.cursorLeft) }
        }

        guard hovering, status == .closed, AppSettings.shared.openOnHover,
              LiveCollapse.allowsHoverOpen(isRecording: isRecording) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.isHovering, self.status == .closed else { return }
            self.open(reason: .hover)
        }
        hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: work)
    }

    private func handleMouseDown(_ event: NSEvent? = nil) {
        // The menu bar item toggles the panel itself; treating its click as "outside" would
        // close the panel and let the item's action reopen it.
        if StatusItemController.owns(event) { return }
        let location = NSEvent.mouseLocation
        switch status {
        case .opened:
            if !geometry.isPointInOpenedPanel(location, size: openedSize) {
                close()
                repostClick(at: location)
            }
        case .closed:
            if isPointInClosedNotch(location) {
                open(reason: .click, byClick: true)
            }
        }
    }

    /// Re-post a click that closed the panel so it still reaches the app underneath.
    private func repostClick(at location: CGPoint) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            // CG event coordinates are flipped against the primary screen.
            guard let primary = NSScreen.screens.first else { return }
            let point = CGPoint(x: location.x, y: primary.frame.height - location.y)
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)?
                .post(tap: .cghidEventTap)
            CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
    }

    // MARK: - Actions

    /// Opens the panel. `requested` is a screen someone asked for (deep link, recorder, router);
    /// without one, a click or hover on the notch lands on the recorder's preferred screen.
    func open(reason: NotchOpenReason = .unknown, requested: NotchContent? = nil, byClick: Bool = false) {
        openReason = reason
        // A router request while the user's panel is already open keeps its focus state.
        if status != .opened || byClick { openedByClick = Self.takesFocus(reason: reason, byClick: byClick) }
        content = Self.content(
            toOpen: requested,
            reason: reason,
            wasOpened: status == .opened,
            current: content,
            preferred: AppEnvironment.shared.recorder.preferredContent
        )
        status = .opened
        scheduleCollapse(.opened)
    }

    /// Which screen an open shows. An explicit request always wins (qullaq://open/history used to
    /// land on home because the click reason replaced it). Opening the closed notch by hand
    /// (click, hover) jumps to the preferred screen, e.g. the live view while recording; anything
    /// else keeps the current screen.
    static func content(
        toOpen requested: NotchContent?,
        reason: NotchOpenReason,
        wasOpened: Bool,
        current: NotchContent,
        preferred: @autoclosure () -> NotchContent
    ) -> NotchContent {
        if let requested { return requested }
        if !wasOpened, reason == .click || reason == .hover { return preferred() }
        return current
    }

    func close() {
        cancelCollapse()
        status = .closed
    }

    func show(_ content: NotchContent) {
        self.content = content
        if status == .opened { scheduleCollapse(.opened) }
    }

    // MARK: - Live panel fold-back while recording

    private var cursorInsideOpened: Bool {
        status == .opened && geometry.isPointInOpenedPanel(NSEvent.mouseLocation, size: openedSize)
    }

    private func scheduleCollapse(_ trigger: LiveCollapse.Trigger) {
        cancelCollapse()
        guard let delay = LiveCollapse.delay(
            for: trigger, isRecording: isRecording, content: content, cursorInside: cursorInsideOpened
        ) else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard LiveCollapse.shouldCollapse(
                isOpened: self.status == .opened, isRecording: self.isRecording,
                content: self.content, cursorInside: self.cursorInsideOpened
            ) else { return }
            logger.info("Live panel collapsed while recording (\(trigger == .opened ? "after open" : "cursor left", privacy: .public))")
            self.close()
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelCollapse() {
        collapseWork?.cancel()
        collapseWork = nil
    }

    func performBootAnimation() {
        open(reason: .boot)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in
            guard let self, self.openReason == .boot else { return }
            self.close()
        }
    }
}
