//
//  ScreenSelector.swift
//  Qullaq
//
//  Adapted from Claude Island (Apache-2.0); see NOTICE.
//

import AppKit
import Combine

enum ScreenSelectionMode: String, Codable {
    case automatic
    case specificScreen
}

struct ScreenIdentifier: Codable, Equatable, Hashable {
    let displayID: CGDirectDisplayID?
    let localizedName: String

    init(screen: NSScreen) {
        displayID = screen.displayID
        localizedName = screen.localizedName
    }

    func matches(_ screen: NSScreen) -> Bool {
        if let displayID, displayID == screen.displayID { return true }
        return localizedName == screen.localizedName
    }
}

@MainActor
final class ScreenSelector: ObservableObject {
    static let shared = ScreenSelector()

    @Published private(set) var availableScreens: [NSScreen] = []
    @Published private(set) var selectedScreen: NSScreen?
    @Published private(set) var selectionMode: ScreenSelectionMode = .automatic

    private let modeKey = "screenSelectionMode"
    private let screenKey = "selectedScreenIdentifier"
    private var savedIdentifier: ScreenIdentifier?

    private init() {
        if let raw = UserDefaults.standard.string(forKey: modeKey), let mode = ScreenSelectionMode(rawValue: raw) {
            selectionMode = mode
        }
        if let data = UserDefaults.standard.data(forKey: screenKey),
           let identifier = try? JSONDecoder().decode(ScreenIdentifier.self, from: data) {
            savedIdentifier = identifier
        }
        refreshScreens()
    }

    func refreshScreens() {
        availableScreens = NSScreen.screens
        selectedScreen = resolve()
    }

    func select(_ screen: NSScreen) {
        selectionMode = .specificScreen
        savedIdentifier = ScreenIdentifier(screen: screen)
        selectedScreen = screen
        save()
    }

    func selectAutomatic() {
        selectionMode = .automatic
        savedIdentifier = nil
        selectedScreen = resolve()
        save()
    }

    func isSelected(_ screen: NSScreen) -> Bool {
        selectedScreen?.displayID == screen.displayID
    }

    private func resolve() -> NSScreen? {
        if selectionMode == .specificScreen,
           let identifier = savedIdentifier,
           let match = availableScreens.first(where: { identifier.matches($0) }) {
            return match
        }
        return NSScreen.builtin ?? NSScreen.main
    }

    private func save() {
        UserDefaults.standard.set(selectionMode.rawValue, forKey: modeKey)
        if let savedIdentifier, let data = try? JSONEncoder().encode(savedIdentifier) {
            UserDefaults.standard.set(data, forKey: screenKey)
        } else {
            UserDefaults.standard.removeObject(forKey: screenKey)
        }
    }
}
