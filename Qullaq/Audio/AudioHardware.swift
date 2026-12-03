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

/// Normalized 0...1 level for meters: maps -50 dBFS...0 dBFS RMS onto 0...1.
enum AudioLevel {
    static func rms(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for sample in samples { sum += sample * sample }
        return (sum / Float(samples.count)).squareRoot()
    }

    static func normalized(_ samples: [Float]) -> Float {
        let value = rms(samples)
        guard value > 0 else { return 0 }
        let db = 20 * log10(value)
        return max(0, min(1, (db + 50) / 50))
    }
}
