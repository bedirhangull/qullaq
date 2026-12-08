//
//  AudioLevelTests.swift
//  QullaqTests
//
//  Raw levels vs the meter scale: a quiet room sits below the meter's -50 dBFS floor and must
//  still be measurable in dBFS.
//

import XCTest
@testable import Qullaq

final class AudioLevelTests: XCTestCase {
    func testDBFS() {
        XCTAssertEqual(AudioLevel.dBFS(1), 0, accuracy: 0.001)
        XCTAssertEqual(AudioLevel.dBFS(0.1), -20, accuracy: 0.001)
        XCTAssertEqual(AudioLevel.dBFS(0), AudioLevel.silenceDB)
    }

    func testMeterScaleFloorsBelowMinus50() {
        XCTAssertEqual(AudioLevel.normalized(rms: 0.001), 0, "-60 dBFS shows as 0 on the meter")
        XCTAssertEqual(AudioLevel.normalized(rms: 0.1), 0.6, accuracy: 0.001, "-20 dBFS")
        XCTAssertEqual(AudioLevel.normalized(rms: 1), 1)
        XCTAssertEqual(AudioLevel.normalized([0.1, -0.1, 0.1, -0.1]), AudioLevel.normalized(rms: 0.1), accuracy: 0.0001)
    }

    func testRMSFromPointerMatchesArray() {
        let samples: [Float] = [0.5, -0.25, 0.125, 0]
        let fromPointer = samples.withUnsafeBufferPointer { AudioLevel.rms($0.baseAddress!, count: $0.count) }
        XCTAssertEqual(fromPointer, AudioLevel.rms(samples), accuracy: 0.0001)
    }

    func testProbeSummarizesTheFirstTwoSeconds() {
        var probe = LevelProbe(duration: 2)
        // 48 kHz, 4800-frame buffers: 10 per second. One silent buffer, then room noise.
        XCTAssertNil(probe.add(rms: 0, peak: 0, frames: 4800, sampleRate: 48_000))
        var summary: String?
        for _ in 0..<19 {
            summary = probe.add(rms: 0.001, peak: 0.004, frames: 4800, sampleRate: 48_000) ?? summary
        }
        XCTAssertTrue(probe.isDone)
        XCTAssertEqual(probe.buffers, 20)
        XCTAssertEqual(probe.zeroBuffers, 1)
        XCTAssertEqual(AudioLevel.dBFS(probe.maxRMS), -60, accuracy: 0.01)
        XCTAssertNotNil(summary)
        XCTAssertTrue(summary!.contains("1 all-zero"), summary!)
        XCTAssertNil(probe.add(rms: 0.5, peak: 0.9, frames: 4800, sampleRate: 48_000), "reports only once")
    }
}
