//
//  StatusItemController.swift
//  Qullaq
//
//  On a display without a camera notch there is nothing to blend into, so instead of a black
//  pill in the middle of the menu bar Qullaq shows its pixel logo as a menu bar item. Clicking it
//  opens or closes the same panel (top center). The logo is always static (design spec).
//

import AppKit

@MainActor
final class StatusItemController {
    /// The live controller, so the notch's click monitor can ignore clicks on the item.
    private(set) static weak var current: StatusItemController?

    private let item: NSStatusItem
    private let toggle: () -> Void

    init(toggle: @escaping () -> Void) {
        self.toggle = toggle
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = Self.logoImage()
            button.imagePosition = .imageOnly
            button.toolTip = "qullaq"
            button.setAccessibilityLabel("qullaq")
            button.target = self
            button.action = #selector(clicked)
        }

        Self.current = self
    }

    func remove() {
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

    /// The 18 pt pixel logo in #9418ED, always static (the spec's logo never blinks); deliberately
    /// not a template image.
    static func logoImage() -> NSImage {
        QLogoGrid.image(size: QTokens.Size.logoNotch)
    }
}
