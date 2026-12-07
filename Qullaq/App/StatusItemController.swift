//
//  StatusItemController.swift
//  Qullaq
//
//  On a display without a camera notch there is nothing to blend into, so instead of a black
//  pill in the middle of the menu bar Qullaq shows its pixel ear as a menu bar item. Clicking it
//  opens or closes the same panel (top center). The ear breathes while a meeting is detected or
//  a recording runs.
//

import AppKit
import Combine

@MainActor
final class StatusItemController {
    /// The live controller, so the notch's click monitor can ignore clicks on the item.
    private(set) static weak var current: StatusItemController?

    private let item: NSStatusItem
    private let images: (full: NSImage, dim: NSImage)
    private var cancellables = Set<AnyCancellable>()
    private var pulseTimer: Timer?
    private var dimmed = false
    private let toggle: () -> Void

    init(toggle: @escaping () -> Void) {
        self.toggle = toggle
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        images = (Self.earImage(alpha: 1), Self.earImage(alpha: 0.45))
        if let button = item.button {
            button.image = images.full
            button.imagePosition = .imageOnly
            button.toolTip = "Qullaq"
            button.setAccessibilityLabel("Qullaq")
            button.target = self
            button.action = #selector(clicked)
        }

        let environment = AppEnvironment.shared
        environment.recorder.$phase.combineLatest(environment.meetingWatcher.$prompt)
            .map { phase, prompt in phase == .recording || (phase == .idle && prompt != nil) }
            .removeDuplicates()
            .sink { [weak self] listening in self?.setPulsing(listening) }
            .store(in: &cancellables)

        Self.current = self
    }

    func remove() {
        pulseTimer?.invalidate()
        pulseTimer = nil
        cancellables.removeAll()
        NSStatusBar.system.removeStatusItem(item)
        if Self.current === self { Self.current = nil }
    }

    /// True for a mouse-down on the status item, which its own action handles. Without this the
    /// notch's outside-click monitor would close the panel and the action would reopen it.
    static func owns(_ event: NSEvent?) -> Bool {
        guard let current, let button = current.item.button, let window = button.window else { return false }
        if let event, event.window === window { return true }
        return window.frame.contains(NSEvent.mouseLocation)
    }

    @objc private func clicked() {
        toggle()
    }

    private func setPulsing(_ on: Bool) {
        pulseTimer?.invalidate()
        pulseTimer = nil
        dimmed = false
        item.button?.image = images.full
        guard on, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        pulseTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.dimmed.toggle()
                self.item.button?.image = self.dimmed ? self.images.dim : self.images.full
            }
        }
    }

    /// The small pixel ear in the brand violet; deliberately not a template image.
    static func earImage(alpha: CGFloat) -> NSImage {
        let rows = PixelArt.earSmall
        let pixel: CGFloat = 1.5
        let size = NSSize(width: CGFloat(PixelArt.width(rows)) * pixel, height: CGFloat(rows.count) * pixel)
        let image = NSImage(size: size, flipped: true) { _ in
            Q.statusIcon.withAlphaComponent(alpha).setFill()
            for (y, row) in rows.enumerated() {
                for (x, character) in row.enumerated() where character == "#" {
                    NSRect(x: CGFloat(x) * pixel, y: CGFloat(y) * pixel, width: pixel, height: pixel).fill()
                }
            }
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = "Qullaq"
        return image
    }
}
