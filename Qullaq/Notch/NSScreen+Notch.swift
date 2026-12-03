//
//  NSScreen+Notch.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit

extension NSScreen {
    /// Size of the camera housing on this screen, measured from the safe area.
    var notchSize: CGSize {
        guard safeAreaInsets.top > 0 else {
            // Non-notch displays get a notch-sized target so there is something to click.
            return CGSize(width: 224, height: 32)
        }

        let notchHeight = safeAreaInsets.top
        let leftPadding = auxiliaryTopLeftArea?.width ?? 0
        let rightPadding = auxiliaryTopRightArea?.width ?? 0

        guard leftPadding > 0, rightPadding > 0 else {
            return CGSize(width: 180, height: notchHeight)
        }

        // +4 matches the visual edge of the hardware notch.
        return CGSize(width: frame.width - leftPadding - rightPadding + 4, height: notchHeight)
    }

    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }

    var isBuiltinDisplay: Bool {
        guard let id = displayID else { return false }
        return CGDisplayIsBuiltin(id) != 0
    }

    static var builtin: NSScreen? {
        screens.first(where: { $0.isBuiltinDisplay }) ?? NSScreen.main
    }

    var hasPhysicalNotch: Bool { safeAreaInsets.top > 0 }
}
