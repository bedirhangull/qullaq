//
//  OutputRoute.swift
//  Qullaq
//
//  Where the Mac's sound goes right now (speakers vs headphones), read from the default
//  output device, and the policy that turns it into "use echo cancellation or not".
//

import CoreAudio
import Foundation

/// User setting for Apple voice processing (echo cancellation) on the microphone.
enum EchoCancellationMode: String, CaseIterable, Identifiable, Codable, Sendable {
    /// On for speakers, off for headphones; follows device changes during a recording.
    case auto
    case on
    case off

    var id: String { rawValue }

    var label: String {
        switch self {
        case .auto: return "Otomatik"
        case .on: return "Açık"
        case .off: return "Kapalı"
        }
    }
}

/// The kind of device the default output is.
enum OutputTransport: Equatable, Sendable {
    case builtInSpeaker
    case builtInHeadphones
    /// Built-in output whose data source could not be read.
    case builtInUnknown
    case bluetooth
    /// USB, Thunderbolt, PCI and similar external interfaces.
    case external
    /// HDMI / DisplayPort monitors.
    case display
    case airPlay
    /// Virtual and aggregate devices (meeting app drivers, loopback tools).
    case virtual
    case unknown
}

struct OutputRoute: Equatable, Sendable {
    var transport: OutputTransport
    var deviceName: String?
    /// The output device is also the default input (a USB/Bluetooth headset).
    var isAlsoDefaultInput: Bool

    /// Reads the current default output device. Returns `.unknown` when Core Audio does not answer.
    static func current() -> OutputRoute {
        guard let device = try? AudioHW.defaultOutputDevice(), device != AudioHW.unknown else {
            return OutputRoute(transport: .unknown, deviceName: nil, isAlsoDefaultInput: false)
        }
        let transportType = (try? AudioHW.read(device, kAudioDevicePropertyTransportType, initial: UInt32(0))) ?? 0
        let dataSource = try? AudioHW.read(
            device, kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput, initial: UInt32(0)
        )
        let input = try? AudioHW.defaultInputDevice()
        return OutputRoute(
            transport: transport(type: transportType, dataSource: dataSource),
            deviceName: try? AudioHW.readString(device, kAudioObjectPropertyName),
            isAlsoDefaultInput: input == device
        )
    }

    /// Built-in output data sources (IOAudioTypes.h `kIOAudioOutputPortSubType…`).
    static let internalSpeakerSource: UInt32 = 0x6973_706B // 'ispk'
    static let headphonesSource: UInt32 = 0x6864_706E // 'hdpn'

    static func transport(type: UInt32, dataSource: UInt32?) -> OutputTransport {
        switch type {
        case kAudioDeviceTransportTypeBuiltIn:
            switch dataSource {
            case internalSpeakerSource?: return .builtInSpeaker
            case headphonesSource?: return .builtInHeadphones
            default: return .builtInUnknown
            }
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            return .bluetooth
        case kAudioDeviceTransportTypeUSB, kAudioDeviceTransportTypeThunderbolt,
             kAudioDeviceTransportTypePCI, kAudioDeviceTransportTypeFireWire:
            return .external
        case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort:
            return .display
        case kAudioDeviceTransportTypeAirPlay:
            return .airPlay
        case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate, kAudioDeviceTransportTypeAutoAggregate:
            return .virtual
        default:
            return .unknown
        }
    }
}

enum EchoPolicy {
    /// Whether the call is probably coming out of speakers the microphone can hear.
    /// Unknown routes count as speakers: needless echo cancellation costs less than a doubled transcript.
    static func playsThroughSpeakers(_ route: OutputRoute) -> Bool {
        switch route.transport {
        case .builtInHeadphones, .bluetooth:
            // Bluetooth speakers exist but cannot be told apart from earbuds; "Açık" covers them.
            return false
        case .external:
            // One device for both directions is a headset; output-only is an interface with speakers.
            return !route.isAlsoDefaultInput
        case .builtInSpeaker, .builtInUnknown, .display, .airPlay, .virtual, .unknown:
            return true
        }
    }

    static func shouldCancelEcho(mode: EchoCancellationMode, route: OutputRoute) -> Bool {
        switch mode {
        case .on: return true
        case .off: return false
        case .auto: return playsThroughSpeakers(route)
        }
    }
}
