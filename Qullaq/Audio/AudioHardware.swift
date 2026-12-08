//
//  AudioHardware.swift
//  Qullaq
//
//  Small helpers over the Core Audio HAL property API.
//

import AudioToolbox
import CoreAudio
import Foundation

enum AudioHW {
    static let systemObject = AudioObjectID(kAudioObjectSystemObject)
    static let unknown = AudioObjectID(kAudioObjectUnknown)

    static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    /// Reads a fixed-size property value.
    static func read<T>(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
        initial: T
    ) throws -> T {
        var addr = address(selector, scope: scope)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(object, &addr, 0, nil, &size, pointer)
        }
        guard status == noErr else {
            throw AudioCaptureError.coreAudio(fourCC(selector), status)
        }
        return value
    }

    /// Reads a CFString property (device UID, bundle ID, ...).
    static func readString(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) throws -> String {
        var addr = address(selector, scope: scope)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let status = withUnsafeMutablePointer(to: &value) { pointer in
            AudioObjectGetPropertyData(object, &addr, 0, nil, &size, pointer)
        }
        guard status == noErr, let string = value?.takeRetainedValue() else {
            throw AudioCaptureError.coreAudio(fourCC(selector), status)
        }
        return string as String
    }

    /// Reads an array of audio object IDs (process list, device list, ...).
    static func readObjectIDs(
        _ object: AudioObjectID,
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) throws -> [AudioObjectID] {
        var addr = address(selector, scope: scope)
        var size: UInt32 = 0
        var status = AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size)
        guard status == noErr else { throw AudioCaptureError.coreAudio(fourCC(selector), status) }
        let count = Int(size) / MemoryLayout<AudioObjectID>.stride
        guard count > 0 else { return [] }
        var ids = [AudioObjectID](repeating: unknown, count: count)
        status = ids.withUnsafeMutableBufferPointer { buffer in
            AudioObjectGetPropertyData(object, &addr, 0, nil, &size, buffer.baseAddress!)
        }
        guard status == noErr else { throw AudioCaptureError.coreAudio(fourCC(selector), status) }
        return Array(ids.prefix(Int(size) / MemoryLayout<AudioObjectID>.stride))
    }

    static func defaultOutputDevice() throws -> AudioObjectID {
        try read(systemObject, kAudioHardwarePropertyDefaultOutputDevice, initial: unknown)
    }

    static func defaultInputDevice() throws -> AudioObjectID {
        try read(systemObject, kAudioHardwarePropertyDefaultInputDevice, initial: unknown)
    }

    /// The HAL process object for a PID (used to exclude Qullaq from its own tap).
    static func processObject(for pid: pid_t) -> AudioObjectID? {
        var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var qualifier = pid
        var object = unknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            systemObject, &addr,
            UInt32(MemoryLayout<pid_t>.size), &qualifier,
            &size, &object
        )
        guard status == noErr, object != unknown else { return nil }
        return object
    }

    static func fourCC(_ value: UInt32) -> String {
        let bytes = [24, 16, 8, 0].map { UInt8((value >> UInt32($0)) & 0xFF) }
        if bytes.allSatisfy({ $0 >= 32 && $0 < 127 }) {
            return String(bytes: bytes, encoding: .ascii) ?? "\(value)"
        }
        return "\(value)"
    }
}

/// Levels. Captures report raw RMS (0...1 full scale); meters map -50 dBFS...0 dBFS onto 0...1,
/// so anything quieter than -50 dBFS (a quiet room on a MacBook mic) shows as 0.
enum AudioLevel {
    /// The floor `dBFS` reports for digital silence.
    static let silenceDB: Float = -160

    static func rms(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for sample in samples { sum += sample * sample }
        return (sum / Float(samples.count)).squareRoot()
    }

    static func rms(_ pointer: UnsafePointer<Float>, count: Int) -> Float {
        guard count > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<count { sum += pointer[index] * pointer[index] }
        return (sum / Float(count)).squareRoot()
    }

    static func dBFS(_ value: Float) -> Float {
        guard value > 0 else { return silenceDB }
        return max(silenceDB, 20 * log10(value))
    }

    static func normalized(rms value: Float) -> Float {
        guard value > 0 else { return 0 }
        return max(0, min(1, (dBFS(value) + 50) / 50))
    }

    static func normalized(_ samples: [Float]) -> Float {
        normalized(rms: rms(samples))
    }
}

/// The microphone's first seconds, before any meter scaling: RMS spread, sample peak and how
/// many buffers were pure digital silence (zeros mean no audio at all, e.g. no permission).
struct LevelProbe {
    let duration: TimeInterval
    private(set) var seconds: TimeInterval = 0
    private(set) var buffers = 0
    private(set) var zeroBuffers = 0
    private(set) var minRMS: Float = .greatestFiniteMagnitude
    private(set) var maxRMS: Float = 0
    private var sumSquares: Double = 0
    private var frames = 0
    private(set) var peak: Float = 0
    private(set) var isDone = false

    init(duration: TimeInterval = 2) {
        self.duration = duration
    }

    /// Adds one buffer; returns the summary once `duration` is reached (only once).
    mutating func add(rms: Float, peak bufferPeak: Float, frames count: Int, sampleRate: Double) -> String? {
        guard !isDone, count > 0, sampleRate > 0 else { return nil }
        buffers += 1
        if bufferPeak == 0 { zeroBuffers += 1 }
        minRMS = min(minRMS, rms)
        maxRMS = max(maxRMS, rms)
        sumSquares += Double(rms * rms) * Double(count)
        frames += count
        peak = max(peak, bufferPeak)
        seconds += Double(count) / sampleRate
        guard seconds >= duration else { return nil }
        isDone = true
        return summary
    }

    var summary: String {
        let mean = frames > 0 ? Float((sumSquares / Double(frames)).squareRoot()) : 0
        func db(_ value: Float) -> String { String(format: "%.1f", AudioLevel.dBFS(value)) }
        return "RMS min \(db(minRMS == .greatestFiniteMagnitude ? 0 : minRMS)) / mean \(db(mean)) / max \(db(maxRMS)) dBFS, "
            + "peak \(db(peak)) dBFS, \(buffers) buffers, \(zeroBuffers) all-zero, \(String(format: "%.2f", seconds)) s"
    }
}
