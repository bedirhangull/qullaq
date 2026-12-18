//
//  SystemAudioCapture.swift
//  Qullaq
//
//  The "them" side: everything the Mac plays (the call), captured with a
//  Core Audio process tap (macOS 14.2+). Needs NSAudioCaptureUsageDescription;
//  macOS asks the user the first time a tap is created. If the user declines,
//  the tap delivers silence instead of failing.
//

import AVFoundation
import AudioToolbox
import CoreAudio
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "SystemAudio")

final class SystemAudioCapture: AudioSourceCapture {
    var onSamples: (([Float], UInt64?) -> Void)?
    var onLevel: ((Float) -> Void)?

    private let ioQueue = DispatchQueue(label: "com.qullaq.audio.system.io", qos: .userInitiated)
    private let deliveryQueue = DispatchQueue(label: "com.qullaq.audio.system", qos: .userInitiated)
    private let listenerQueue = DispatchQueue(label: "com.qullaq.audio.system.listener")
    private let lock = NSLock()

    private var isRunning = false
    private var tapID = AudioHW.unknown
    private var aggregateID = AudioHW.unknown
    private var ioProcID: AudioDeviceIOProcID?
    private var outputListener: AudioObjectPropertyListenerBlock?

    init() {}

    deinit {
        stop()
    }

    func start() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !isRunning else { return }
        try startLocked()
        isRunning = true
        installOutputListener()
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard isRunning else { return }
        isRunning = false
        removeOutputListener()
        teardownLocked()
    }

    // MARK: - Tap lifecycle

    private func startLocked() throws {
        // Exclude Qullaq itself so our own sounds never end up in the transcript.
        let excluded = AudioHW.processObject(for: getpid()).map { [$0] } ?? []
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: excluded)
        description.uuid = UUID()
        description.name = "Qullaq System Audio"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        var newTap = AudioHW.unknown
        var status = AudioHardwareCreateProcessTap(description, &newTap)
        guard status == noErr, newTap != AudioHW.unknown else {
            throw AudioCaptureError.tapCreationFailed(status)
        }
        tapID = newTap

        do {
            var streamDescription = try AudioHW.read(tapID, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription())
            guard let format = AVAudioFormat(streamDescription: &streamDescription),
                  let resampler = AudioResampler(inputFormat: format) else {
                throw AudioCaptureError.formatUnsupported
            }

            let outputDevice = try AudioHW.defaultOutputDevice()
            let outputUID = try AudioHW.readString(outputDevice, kAudioDevicePropertyDeviceUID)

            let aggregateDescription: [String: Any] = [
                kAudioAggregateDeviceNameKey: "Qullaq Tap",
                kAudioAggregateDeviceUIDKey: "com.qullaq.tap.\(UUID().uuidString)",
                kAudioAggregateDeviceMainSubDeviceKey: outputUID,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceSubDeviceListKey: [
                    [kAudioSubDeviceUIDKey: outputUID],
                ],
                kAudioAggregateDeviceTapListKey: [
                    [
                        kAudioSubTapDriftCompensationKey: true,
                        kAudioSubTapUIDKey: description.uuid.uuidString,
                    ],
                ],
            ]

            var newAggregate = AudioHW.unknown
            status = AudioHardwareCreateAggregateDevice(aggregateDescription as CFDictionary, &newAggregate)
            guard status == noErr, newAggregate != AudioHW.unknown else {
                throw AudioCaptureError.aggregateDeviceFailed(status)
            }
            aggregateID = newAggregate

            var procID: AudioDeviceIOProcID?
            status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, ioQueue) { [weak self] _, inputData, inputTime, _, _ in
                // The buffer list is only valid inside this block: convert right away.
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: inputData, deallocator: nil) else { return }
                let samples = resampler.convert(buffer)
                guard !samples.isEmpty, let self else { return }
                let level = AudioLevel.normalized(samples)
                let stamp = inputTime.pointee
                let hostTime: UInt64? = stamp.mFlags.contains(.hostTimeValid) && stamp.mHostTime != 0 ? stamp.mHostTime : nil
                self.deliveryQueue.async {
                    self.onLevel?(level)
                    self.onSamples?(samples, hostTime)
                }
            }
            guard status == noErr, let procID else {
                throw AudioCaptureError.ioProcFailed(status)
            }
            ioProcID = procID

            status = AudioDeviceStart(aggregateID, procID)
            guard status == noErr else {
                throw AudioCaptureError.ioProcFailed(status)
            }
            logger.info("System audio tap running on output \(outputUID, privacy: .public)")
        } catch {
            teardownLocked()
            throw error
        }
    }

    private func teardownLocked() {
        if aggregateID != AudioHW.unknown {
            if let ioProcID {
                AudioDeviceStop(aggregateID, ioProcID)
                AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        ioProcID = nil
        aggregateID = AudioHW.unknown

        if tapID != AudioHW.unknown {
            AudioHardwareDestroyProcessTap(tapID)
        }
        tapID = AudioHW.unknown
    }

    // MARK: - Default output changes

    private func installOutputListener() {
        var addr = AudioHW.address(kAudioHardwarePropertyDefaultOutputDevice)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.restartForNewOutput()
        }
        let status = AudioObjectAddPropertyListenerBlock(AudioHW.systemObject, &addr, listenerQueue, block)
        if status == noErr {
            outputListener = block
        }
    }

    private func removeOutputListener() {
        guard let outputListener else { return }
        var addr = AudioHW.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectRemovePropertyListenerBlock(AudioHW.systemObject, &addr, listenerQueue, outputListener)
        self.outputListener = nil
    }

    /// The aggregate device is clocked by the output it was built on; rebuild it when the output changes.
    private func restartForNewOutput() {
        lock.lock()
        defer { lock.unlock() }
        guard isRunning else { return }
        logger.info("Default output changed; rebuilding system audio tap")
        teardownLocked()
        do {
            try startLocked()
        } catch {
            logger.error("System audio restart failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
