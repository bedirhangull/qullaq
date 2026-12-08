import XCTest
@testable import Qullaq

final class WaveMathTests: XCTestCase {
    func testAttackIsFastAndReleaseIsSlow() {
        // After 30 ms rising, one attack time constant: 63% of the way.
        let up = WaveMath.smoothed(previous: 0, target: 1, dt: 0.03, attack: 0.03, release: 0.2)
        XCTAssertEqual(up, 1 - exp(-1), accuracy: 0.001)
        // After the same 30 ms falling, only 14% of the way down.
        let down = WaveMath.smoothed(previous: 1, target: 0, dt: 0.03, attack: 0.03, release: 0.2)
        XCTAssertEqual(down, exp(-0.15), accuracy: 0.001)
        XCTAssertGreaterThan(down, 0.8)
    }

    func testSmoothingIsFrameRateIndependent() {
        var sixty = 0.0
        for _ in 0..<6 { sixty = WaveMath.smoothed(previous: sixty, target: 1, dt: 1.0 / 60, attack: 0.03, release: 0.2) }
        let once = WaveMath.smoothed(previous: 0, target: 1, dt: 0.1, attack: 0.03, release: 0.2)
        XCTAssertEqual(sixty, once, accuracy: 0.0001)
        XCTAssertEqual(WaveMath.smoothed(previous: 0.4, target: 1, dt: 0, attack: 0.03, release: 0.2), 0.4)
    }

    func testSilenceIsABaselineAndLoudSpeechFillsTheLane() {
        XCTAssertEqual(WaveMath.barHeight(level: 0, height: 21.5, baseline: 1.5, gain: 1.35), 1.5)
        XCTAssertEqual(WaveMath.barHeight(level: 1, height: 21.5, baseline: 1.5, gain: 1.35), 21.5)
        // Normal speech at -30 dBFS → 0.4 on the -50…0 scale → 40% of the lane.
        let gain = QTokens.Motion.waveLiveGain
        XCTAssertEqual(WaveMath.barHeight(level: Double(AudioLevel.normalized(rms: pow(10, -30.0 / 20))), height: 20, baseline: 1.5, gain: gain), 8, accuracy: 0.05)
        // Loud system audio (`say` at -12 dBFS, 2026-12-07) no longer pins the lane at full height.
        let loud = WaveMath.barHeight(level: Double(AudioLevel.normalized(rms: pow(10, -12.0 / 20))), height: 20, baseline: 1.5, gain: gain)
        XCTAssertLessThan(loud, 20 * 0.8)
    }

    func testHistoryFlowsRightToLeftOneBarPerColumn() {
        var history = WaveHistory(count: 4, column: 0.05)
        history.advance(toward: 1, dt: 0.05)
        XCTAssertGreaterThan(history.columns.last ?? 0, 0.8, "a loud 50 ms becomes the newest bar")
        XCTAssertEqual(history.columns.first, 0)
        history.advance(toward: 0, dt: 0.15)
        // Three more bars pushed: the loud one moved three places left.
        XCTAssertGreaterThan(history.columns[0], 0.8)
        XCTAssertLessThan(history.columns[3], history.columns[1], "release decays bar by bar")
        XCTAssertEqual(history.columns.count, 4)
    }

    func testPhaseSlidesBetweenColumns() {
        var history = WaveHistory(count: 4, column: 0.05)
        history.advance(toward: 0, dt: 0.025)
        XCTAssertEqual(history.phase, 0.5, accuracy: 0.01)
    }

    func testLongGapIsCapped() {
        var history = WaveHistory(count: 100, column: 0.05)
        history.advance(toward: 1, dt: 10)
        // 0.25 s cap → about 5 bars (float steps may land just short of the 5th), not 200.
        XCTAssertTrue((4...5).contains(history.columns.filter { $0 > 0 }.count))
    }
}
