//
//  OutputRouteMonitor.swift
//  Qullaq
//
//  Reports output route changes: the default output device switching (AirPods connect,
//  a monitor is plugged in) and the built-in output's data source changing (headphones
//  plugged into the jack change the data source, not the device).
//

import CoreAudio
import Foundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "OutputRoute")

final class OutputRouteMonitor {
    /// Called on a private serial queue with the new route, only when it actually changed.
    var onChange: ((OutputRoute) -> Void)?

    private let queue = DispatchQueue(label: "com.qullaq.audio.route")
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var sourceListener: (device: AudioObjectID, block: AudioObjectPropertyListenerBlock)?
    private var lastRoute: OutputRoute?

    init() {}

    deinit {
        stop()
    }

    /// Starts listening and returns the route at this moment.
    @discardableResult
    func start() -> OutputRoute {
        queue.sync {
            if deviceListener == nil {
                var addr = AudioHW.address(kAudioHardwarePropertyDefaultOutputDevice)
                let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                    self?.outputDeviceChanged()
                }
                if AudioObjectAddPropertyListenerBlock(AudioHW.systemObject, &addr, queue, block) == noErr {
                    deviceListener = block
                }
            }
            attachSourceListener()
            let route = OutputRoute.current()
            lastRoute = route
            return route
        }
    }

    func stop() {
        queue.sync {
            if let deviceListener {
                var addr = AudioHW.address(kAudioHardwarePropertyDefaultOutputDevice)
                AudioObjectRemovePropertyListenerBlock(AudioHW.systemObject, &addr, queue, deviceListener)
            }
            deviceListener = nil
            detachSourceListener()
            onChange = nil
        }
    }

    // MARK: - On `queue`

    private func outputDeviceChanged() {
        attachSourceListener()
        publishIfChanged()
    }

    private func publishIfChanged() {
        let route = OutputRoute.current()
        guard route != lastRoute else { return }
        lastRoute = route
        logger.info("Output route: \(String(describing: route.transport), privacy: .public) \(route.deviceName ?? "?", privacy: .public)")
        onChange?(route)
    }

    private static var sourceAddress: AudioObjectPropertyAddress {
        AudioHW.address(kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput)
    }

    private func attachSourceListener() {
        detachSourceListener()
        guard let device = try? AudioHW.defaultOutputDevice(), device != AudioHW.unknown else { return }
        var addr = Self.sourceAddress
        guard AudioObjectHasProperty(device, &addr) else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.publishIfChanged()
        }
        if AudioObjectAddPropertyListenerBlock(device, &addr, queue, block) == noErr {
            sourceListener = (device, block)
        }
    }

    private func detachSourceListener() {
        guard let sourceListener else { return }
        var addr = Self.sourceAddress
        AudioObjectRemovePropertyListenerBlock(sourceListener.device, &addr, queue, sourceListener.block)
        self.sourceListener = nil
    }
}
