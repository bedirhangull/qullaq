//
//  QullaqApp.swift
//  Qullaq — the purple ear in your notch.
//

import SwiftUI

@main
struct QullaqApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Everything lives in the custom notch panel.
        Settings {
            EmptyView()
        }
    }
}
