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
    private let deliveryQueue = DispatchQueue(label: "com.qullaq.audio.mic", qos: .userInitiated)
    private let lock = NSLock()
    private var isRunning = false
    private var configObserver: NSObjectProtocol?
    /// Desired voice processing state; guarded by `lock`.
    private var echoCancellation: Bool
    /// Recent restarts caused by configuration changes, to stop a notification feedback loop.
    /// The first 2 s after each engine start, raw (before meter scaling); touched only on the tap thread.
    private var probe = LevelProbe()
    private var recentRestarts: [Date] = []

    init(echoCancellation: Bool) {
        self.echoCancellation = echoCancellation
    }

    /// Whether Apple voice processing is on right now (it can fail to turn on).
    var isEchoCancellationActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isRunning && engine.inputNode.isVoiceProcessingEnabled
    }

    /// Turns echo cancellation on or off. While running, the engine is rebuilt (a short gap,
    /// which the chunker's clock alignment absorbs).
    func setEchoCancellation(_ enabled: Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard enabled != echoCancellation else { return }
        echoCancellation = enabled
        guard isRunning else { return }
        logger.info("Echo cancellation \(enabled ? "on" : "off", privacy: .public); rebuilding microphone")
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        do {
            try startEngineLocked()
        } catch {
            logger.error("Microphone rebuild failed: \(error.localizedDescription, privacy: .public)")
        }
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

    static var permissionName: String {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return "authorized"
        case .notDetermined: return "notDetermined"
        case .denied: return "denied"
        case .restricted: return "restricted"
        @unknown default: return "unknown"
        }
    }

    /// The default input device's name (what AVAudioEngine records from).
    static var inputDeviceName: String {
        guard let device = try? AudioHW.defaultInputDevice(),
              let name = try? AudioHW.readString(device, kAudioObjectPropertyName) else { return "?" }
        return name
    }

    static func describe(_ format: AVAudioFormat) -> String {
        "\(Int(format.sampleRate)) Hz × \(format.channelCount) ch"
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

        // Only flip voice processing when it differs: every flip posts a configuration change.
        if input.isVoiceProcessingEnabled != echoCancellation {
            do {
                try input.setVoiceProcessingEnabled(echoCancellation)
                if echoCancellation {
                    input.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(
                        enableAdvancedDucking: false,
                        duckingLevel: .min
                    )
                }
            } catch {
                logger.warning("Voice processing could not be \(self.echoCancellation ? "enabled" : "disabled", privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }

        let format = input.outputFormat(forBus: 0)
        #if DEBUG
        logger.info("Mic engine start: voice processing \(input.isVoiceProcessingEnabled ? "on" : "off", privacy: .public), \(format.sampleRate, format: .fixed(precision: 0)) Hz × \(format.channelCount) ch")
        #endif
        logger.info("Mic: permission \(Self.permissionName, privacy: .public), device \(Self.inputDeviceName, privacy: .public), hardware \(Self.describe(input.inputFormat(forBus: 0)), privacy: .public), tap \(Self.describe(format), privacy: .public)")
        probe = LevelProbe()
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioCaptureError.noInputDevice }
        // Voice processing puts the echo-cancelled voice on channel 0 of a multichannel input.
        let firstChannelOnly = input.isVoiceProcessingEnabled && format.channelCount > 1
        guard let resampler = AudioResampler(inputFormat: format, firstChannelOnly: firstChannelOnly) else { throw AudioCaptureError.formatUnsupported }

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, when in
            // The tap runs on one audio thread, so the resampler is only touched here.
            guard let self else { return }
            if !self.probe.isDone, let channel = buffer.floatChannelData?[0] {
                // Raw device samples, before resampling and meter scaling.
                let count = Int(buffer.frameLength)
                var peak: Float = 0
                for index in 0..<count { peak = max(peak, abs(channel[index])) }
                if let summary = self.probe.add(rms: AudioLevel.rms(channel, count: count), peak: peak, frames: count, sampleRate: buffer.format.sampleRate) {
                    logger.info("Mic first 2 s: \(summary, privacy: .public)")
                }
            }
            let samples = resampler.convert(buffer)
            guard !samples.isEmpty else { return }
            let level = AudioLevel.rms(samples)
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
        // Our own rebuild (voice processing on/off) also posts this; nothing to do if it already runs.
        guard !engine.isRunning else { return }
        let now = Date()
        recentRestarts = recentRestarts.filter { now.timeIntervalSince($0) < 10 } + [now]
        guard recentRestarts.count <= 5 else {
            logger.error("Microphone keeps reconfiguring; retrying in 10 s")
            deliveryQueue.asyncAfter(deadline: .now() + 10) { [weak self] in
                self?.restartAfterConfigurationChange()
            }
            return
        }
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
