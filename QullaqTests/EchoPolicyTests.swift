//
//  EchoPolicyTests.swift
//  QullaqTests
//

import CoreAudio
import XCTest
@testable import Qullaq

final class EchoPolicyTests: XCTestCase {
    private func route(_ transport: OutputTransport, headset: Bool = false) -> OutputRoute {
        OutputRoute(transport: transport, deviceName: nil, isAlsoDefaultInput: headset)
    }

    func testTransportMapping() {
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeBuiltIn, dataSource: OutputRoute.internalSpeakerSource), .builtInSpeaker)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeBuiltIn, dataSource: OutputRoute.headphonesSource), .builtInHeadphones)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeBuiltIn, dataSource: nil), .builtInUnknown)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeBluetooth, dataSource: nil), .bluetooth)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeBluetoothLE, dataSource: nil), .bluetooth)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeUSB, dataSource: nil), .external)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeHDMI, dataSource: nil), .display)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeDisplayPort, dataSource: nil), .display)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeAirPlay, dataSource: nil), .airPlay)
        XCTAssertEqual(OutputRoute.transport(type: kAudioDeviceTransportTypeAggregate, dataSource: nil), .virtual)
        XCTAssertEqual(OutputRoute.transport(type: 0, dataSource: nil), .unknown)
    }

    func testDataSourceCodesMatchFourCC() {
        XCTAssertEqual(AudioHW.fourCC(OutputRoute.internalSpeakerSource), "ispk")
        XCTAssertEqual(AudioHW.fourCC(OutputRoute.headphonesSource), "hdpn")
    }

    func testAutoFollowsSpeakersVersusHeadphones() {
        let cases: [(OutputRoute, Bool)] = [
            (route(.builtInSpeaker), true),
            (route(.builtInHeadphones), false),
            (route(.builtInUnknown), true),
            (route(.bluetooth), false),
            (route(.bluetooth, headset: true), false),
            (route(.external, headset: true), false),
            (route(.external, headset: false), true),
            (route(.display), true),
            (route(.airPlay), true),
            (route(.virtual), true),
            (route(.unknown), true),
        ]
        for (route, expected) in cases {
            XCTAssertEqual(EchoPolicy.shouldCancelEcho(mode: .auto, route: route), expected, "\(route.transport)")
        }
    }

    func testOnAndOffIgnoreTheRoute() {
        for transport in [OutputTransport.builtInSpeaker, .builtInHeadphones, .bluetooth, .unknown] {
            XCTAssertTrue(EchoPolicy.shouldCancelEcho(mode: .on, route: route(transport)))
            XCTAssertFalse(EchoPolicy.shouldCancelEcho(mode: .off, route: route(transport)))
        }
    }

    func testMeetingModeNeverUsesVoiceProcessing() {
        // With voice processing on, the system audio tap delivers nothing: the other side is lost.
        for mode in EchoCancellationMode.allCases {
            XCTAssertFalse(LiveTranscriber.wantsEchoCancellation(mode: mode, capture: .meeting), "\(mode)")
        }
    }

    func testRoomModeUsesItOnlyWhenTurnedOn() {
        XCTAssertTrue(LiveTranscriber.wantsEchoCancellation(mode: .on, capture: .room))
        XCTAssertFalse(LiveTranscriber.wantsEchoCancellation(mode: .auto, capture: .room))
        XCTAssertFalse(LiveTranscriber.wantsEchoCancellation(mode: .off, capture: .room))
    }

    // MARK: - Settings migration

    private func freshDefaults() -> UserDefaults {
        let name = "qullaq.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        addTeardownBlock { defaults.removePersistentDomain(forName: name) }
        return defaults
    }

    @MainActor
    func testLegacyToggleOnBecomesOn() {
        let defaults = freshDefaults()
        defaults.set(true, forKey: "echoCancellation")
        XCTAssertEqual(AppSettings.migratedEchoMode(defaults), .on)
        XCTAssertNil(defaults.object(forKey: "echoCancellation"))
        XCTAssertEqual(defaults.string(forKey: "echoMode"), "on")
    }

    @MainActor
    func testLegacyToggleOffBecomesAuto() {
        let defaults = freshDefaults()
        defaults.set(false, forKey: "echoCancellation")
        XCTAssertEqual(AppSettings.migratedEchoMode(defaults), .auto)
    }

    @MainActor
    func testFreshInstallIsAuto() {
        XCTAssertEqual(AppSettings.migratedEchoMode(freshDefaults()), .auto)
    }

    @MainActor
    func testSavedModeWinsOverLegacyKey() {
        let defaults = freshDefaults()
        defaults.set("off", forKey: "echoMode")
        defaults.set(true, forKey: "echoCancellation")
        XCTAssertEqual(AppSettings.migratedEchoMode(defaults), .off)
    }
}
