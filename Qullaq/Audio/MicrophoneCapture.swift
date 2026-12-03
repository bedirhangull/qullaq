//
//  MicrophoneCapture.swift
//  Qullaq
//
//  The "me" side: default input device via AVAudioEngine.
//

import AVFoundation
import os.log

private let logger = Logger(subsystem: "com.qullaq.app", category: "Mic")

final class MicrophoneCapture: AudioSourceCapture {
    var onSamples: (([Float], UInt64?) -> Void)?
    var onLevel: ((Float) -> Void)?

    private let engine = AVAudioEngine()
    private let echoCancellation: Bool
    private let deliveryQueue = DispatchQueue(label: "com.qullaq.audio.mic", qos: .userInitiated)
    private let lock = NSLock()
    private var isRunning = false
    private var configObserver: NSObjectProtocol?

    init(echoCancellation: Bool) {
        self.echoCancellation = echoCancellation
    }

    deinit {
        stop()
    }

    /// Asks for microphone access if macOS has not asked yet.
    static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }

    static var isPermissionDenied: Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        return status == .denied || status == .restricted
    }

    func start() throws {
        lock.lock()
        defer { lock.unlock() }
        guard !isRunning else { return }
        if Self.isPermissionDenied { throw AudioCaptureError.microphonePermissionDenied }

        try startEngineLocked()
        isRunning = true

        // Device switches (AirPods connecting, etc.) stop the engine; restart on the new device.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: nil
        ) { [weak self] _ in
            self?.restartAfterConfigurationChange()
        }
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        guard isRunning else { return }
        isRunning = false
        if let configObserver {
            NotificationCenter.default.removeObserver(configObserver)
        }
        configObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private func startEngineLocked() throws {
        let input = engine.inputNode

        if echoCancellation, !input.isVoiceProcessingEnabled {
            do {
                try input.setVoiceProcessingEnabled(true)
                input.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(
                    enableAdvancedDucking: false,
                    duckingLevel: .min
                )
            } catch {
                logger.warning("Voice processing unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }

        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioCaptureError.noInputDevice }
        guard let resampler = AudioResampler(inputFormat: format) else { throw AudioCaptureError.formatUnsupported }

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, when in
            // The tap runs on one audio thread, so the resampler is only touched here.
            let samples = resampler.convert(buffer)
            guard !samples.isEmpty, let self else { return }
            let level = AudioLevel.normalized(samples)
            let hostTime: UInt64? = when.isHostTimeValid ? when.hostTime : nil
            self.deliveryQueue.async {
                self.onLevel?(level)
                self.onSamples?(samples, hostTime)
            }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw AudioCaptureError.engineFailed(error.localizedDescription)
        }
    }

    private func restartAfterConfigurationChange() {
        lock.lock()
        defer { lock.unlock() }
        guard isRunning else { return }
        logger.info("Audio configuration changed; restarting microphone")
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        do {
            try startEngineLocked()
        } catch {
            logger.error("Microphone restart failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
