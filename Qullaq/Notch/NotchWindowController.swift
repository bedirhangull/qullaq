//
//  NotchWindowController.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import Combine
import os.log
import SwiftUI

/// Hosting view that only takes clicks inside the visible notch/panel.
final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    var hitTestRect: () -> CGRect = { .zero }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard hitTestRect().contains(point) else { return nil }
        return super.hitTest(point)
    }
}

private let notchLogger = Logger(subsystem: "com.qullaq.app", category: "Notch")

@MainActor
final class NotchWindowController: NSWindowController {
    let viewModel: NotchViewModel
    private var cancellables = Set<AnyCancellable>()

    init(screen: NSScreen) {
        let screenFrame = screen.frame
        let notchSize = screen.notchSize

        // Tall enough for the largest panel.
        let windowHeight: CGFloat = 760
        let windowFrame = NSRect(
            x: screenFrame.origin.x,
            y: screenFrame.maxY - windowHeight,
            width: screenFrame.width,
            height: windowHeight
        )

        let deviceNotchRect = CGRect(
            x: (screenFrame.width - notchSize.width) / 2,
            y: 0,
            width: notchSize.width,
            height: notchSize.height
        )

        viewModel = NotchViewModel(
            deviceNotchRect: deviceNotchRect,
            screenRect: screenFrame,
            windowHeight: windowHeight,
            hasPhysicalNotch: screen.hasPhysicalNotch
        )

        let panel = NotchPanel(contentRect: windowFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.keyboardBlocked = { AppEnvironment.shared.recorder.blocksPanelKeyboard }
        super.init(window: panel)

        let hostingView = PassThroughHostingView(rootView: NotchRootView(viewModel: viewModel))
        hostingView.hitTestRect = { [weak viewModel] in
            guard let vm = viewModel else { return .zero }
            let screenWidth = vm.geometry.screenRect.width
            switch vm.status {
            case .opened:
                let size = vm.openedSize
                return CGRect(x: (screenWidth - size.width) / 2, y: windowHeight - size.height, width: size.width, height: size.height)
            case .closed:
                guard vm.hasPhysicalNotch else { return .zero }
                let width = vm.deviceNotchRect.width + vm.closedExpansion
                return CGRect(
                    x: (screenWidth - width) / 2 - 10,
                    y: windowHeight - vm.deviceNotchRect.height - 5,
                    width: width + 20,
                    height: vm.deviceNotchRect.height + 10
                )
            }
        }
        panel.contentView = hostingView
        panel.setFrame(windowFrame, display: true)

        viewModel.$status
            .receive(on: DispatchQueue.main)
            .sink { [weak panel, weak viewModel] status in
                switch status {
                case .opened:
                    panel?.ignoresMouseEvents = false
                    // Only the user's click on the notch takes keyboard focus (and activates the app).
                    if viewModel?.openedByClick == true {
                        NSApp.activate(ignoringOtherApps: false)
                        panel?.makeKey()
                    }
                    notchLogger.info("Panel opened (reason: \(String(describing: viewModel?.openReason), privacy: .public), by click: \(viewModel?.openedByClick == true), keyboard blocked: \(panel?.keyboardBlocked() == true), key: \(panel?.isKeyWindow == true))")
                case .closed:
                    panel?.ignoresMouseEvents = true
                }
            }
            .store(in: &cancellables)

        // A recording started: the panel must not keep the keyboard (a stray Space would press
        // the focused "Bitir"); hand it back to the app the user was in.
        viewModel.$focusReleaseToken
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak panel] _ in
                panel?.resignKey()
                if NSApp.isActive { NSApp.deactivate() }
                notchLogger.info("Recording started: keyboard released (key: \(panel?.isKeyWindow == true), app active: \(NSApp.isActive))")
            }
            .store(in: &cancellables)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.viewModel.performBootAnimation()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
