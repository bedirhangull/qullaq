//
//  ScreenObserver.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit

final class ScreenObserver {
    private var observer: Any?
    private let onScreenChange: () -> Void

    init(onScreenChange: @escaping () -> Void) {
        self.onScreenChange = onScreenChange
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.onScreenChange()
        }
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }
}
