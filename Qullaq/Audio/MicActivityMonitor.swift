//
//  MicActivityMonitor.swift
//  Qullaq
//
//  Notices when another app (Zoom, Meet in Chrome, Teams, ...) starts using
//  the microphone — the usual sign that a meeting has begun.
//

import AppKit
import Combine
import CoreAudio
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "MicActivity")

@MainActor
final class MicActivityMonitor: ObservableObject {
    @Published private(set) var isMicInUseByOtherApp = false
    /// Localized names of the apps using audio input right now, excluding Qullaq.
    @Published private(set) var activeInputAppNames: [String] = []
    /// The same apps with bundle IDs, to tell meeting apps from others.
    @Published private(set) var activeInputApps: [InputApp] = []

    private let listenerQueue = DispatchQueue.main
    private var listeners: [Listener] = []
    private var timer: Timer?
    private var isStarted = false
    private let ownPID = getpid()
    private let ownBundleID = Bundle.main.bundleIdentifier ?? "com.qullaq.app"

    init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true

        addListener(AudioHW.systemObject, kAudioHardwarePropertyProcessObjectList)
        addListener(AudioHW.systemObject, kAudioHardwarePropertyDefaultInputDevice)
        attachInputDeviceListener()

        // Per-process input changes do not always fire a HAL notification
        // (e.g. while Qullaq itself keeps the device running), so also poll.
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    func stop() {
        guard isStarted else { return }
        isStarted = false
        timer?.invalidate()
        timer = nil
        for listener in listeners {
            remove(listener)
        }
        listeners.removeAll()
        if let inputListener {
            remove(inputListener)
        }
        inputListener = nil
    }

    // MARK: - Listeners

    private typealias Listener = (object: AudioObjectID, address: AudioObjectPropertyAddress, block: AudioObjectPropertyListenerBlock)
    private var inputListener: Listener?

    private func makeListener(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Listener? {
        var addr = AudioHW.address(selector)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated {
                if selector == kAudioHardwarePropertyDefaultInputDevice {
                    self?.attachInputDeviceListener()
                }
                self?.refresh()
            }
        }
        guard AudioObjectAddPropertyListenerBlock(object, &addr, listenerQueue, block) == noErr else { return nil }
        return (object, addr, block)
    }

    private func remove(_ listener: Listener) {
        var addr = listener.address
        AudioObjectRemovePropertyListenerBlock(listener.object, &addr, listenerQueue, listener.block)
    }

    private func addListener(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) {
        if let listener = makeListener(object, selector) {
            listeners.append(listener)
        }
    }

    /// Follows the default input device so "running somewhere" changes on the new device are heard.
    private func attachInputDeviceListener() {
        if let inputListener {
            remove(inputListener)
        }
        inputListener = nil
        guard let device = try? AudioHW.defaultInputDevice(), device != AudioHW.unknown else { return }
        inputListener = makeListener(device, kAudioDevicePropertyDeviceIsRunningSomewhere)
    }

    // MARK: - Scan

    private func refresh() {
        let apps = Self.inputApps(excludingPID: ownPID, excludingBundleID: ownBundleID)
        let names = Array(Set(apps.map(\.name))).sorted()
        if apps != activeInputApps {
            activeInputApps = apps
        }
        if names != activeInputAppNames {
            activeInputAppNames = names
        }
        let inUse = !names.isEmpty
        if inUse != isMicInUseByOtherApp {
            isMicInUseByOtherApp = inUse
            logger.info("Mic in use by other app: \(inUse) \(names.joined(separator: ", "), privacy: .public)")
        }
    }

    nonisolated static func inputApps(excludingPID: pid_t, excludingBundleID: String) -> [InputApp] {
        guard let processes = try? AudioHW.readObjectIDs(AudioHW.systemObject, kAudioHardwarePropertyProcessObjectList) else {
            return []
        }
        var apps: [InputApp] = []
        for process in processes {
            let running = (try? AudioHW.read(process, kAudioProcessPropertyIsRunningInput, initial: UInt32(0))) ?? 0
            guard running != 0 else { continue }
            let pid = (try? AudioHW.read(process, kAudioProcessPropertyPID, initial: pid_t(0))) ?? 0
            guard pid != excludingPID else { continue }
            let bundleID = (try? AudioHW.readString(process, kAudioProcessPropertyBundleID)) ?? ""
            if !bundleID.isEmpty, bundleID == excludingBundleID || bundleID.hasPrefix(excludingBundleID + ".") { continue }
            if MeetingApps.isSystemSpeechService(bundleID) { continue }
            if MeetingApps.isSystemDaemon(bundleID: bundleID, executablePath: executablePath(pid: pid)) { continue }
            let app = InputApp(name: appName(pid: pid, bundleID: bundleID), bundleID: bundleID, pid: pid)
            if !apps.contains(app) {
                apps.append(app)
            }
        }
        return apps.sorted { ($0.name, $0.pid) < ($1.name, $1.pid) }
    }

    nonisolated static func executablePath(pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(cString: buffer)
    }

    /// Resolves helper processes ("com.google.Chrome.helper") to their app's name ("Google Chrome").
    nonisolated static func appName(pid: pid_t, bundleID: String) -> String {
        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular, let name = app.localizedName {
            return name
        }
        var candidate = bundleID
        while !candidate.isEmpty {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: candidate).first,
               let name = app.localizedName {
                return name
            }
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: candidate) {
                return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            }
            guard let dot = candidate.lastIndex(of: ".") else { break }
            candidate = String(candidate[..<dot])
        }
        if let app = NSRunningApplication(processIdentifier: pid), let name = app.localizedName {
            return name
        }
        return bundleID.isEmpty ? "PID \(pid)" : bundleID
    }
}
