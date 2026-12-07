import AVFoundation
import XCTest
@testable import Qullaq

/// The voice-processing input on a MacBook Pro: 48 kHz, 9 discrete channels, the echo-cancelled
/// voice on channel 0 (seen in the 2026-12-07 "Ortam + Açık" test, which produced no text).
final class AudioResamplerTests: XCTestCase {
    private func buffer(channels: AVAudioChannelCount, filled: Set<Int>, amplitude: Float = 0.1) -> AVAudioPCMBuffer {
        let format: AVAudioFormat
        if channels <= 2 {
            format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, channels: channels, interleaved: false)!
        } else {
            let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | UInt32(channels))!
            format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48_000, interleaved: false, channelLayout: layout)
        }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800)!
        buffer.frameLength = 4_800
        for channel in 0..<Int(channels) {
            let data = buffer.floatChannelData![channel]
            for index in 0..<4_800 {
                data[index] = filled.contains(channel) ? amplitude * sin(Float(index) * 0.05) : 0
            }
        }
        return buffer
    }

    func testNineChannelVoiceProcessingInputKeepsTheVoiceOnChannelZero() throws {
        let input = buffer(channels: 9, filled: [0])
        let resampler = try XCTUnwrap(AudioResampler(inputFormat: input.format, firstChannelOnly: true))
        let samples = resampler.convert(input)
        XCTAssertGreaterThan(samples.count, 1_200, "~100 ms at 16 kHz, less the converter's priming on the first buffer")
        XCTAssertGreaterThan(AudioLevel.dBFS(AudioLevel.rms(samples)), -30, "a -23 dBFS tone must pass")
    }

    func testOtherChannelsAreIgnored() throws {
        let input = buffer(channels: 9, filled: [1, 2, 3, 4, 5, 6, 7, 8], amplitude: 0.5)
        let resampler = try XCTUnwrap(AudioResampler(inputFormat: input.format, firstChannelOnly: true))
        XCTAssertEqual(AudioLevel.rms(resampler.convert(input)), 0, accuracy: 1e-6)
    }

    func testMonoAndStereoInputStillConvert() throws {
        for channels: AVAudioChannelCount in [1, 2] {
            let input = buffer(channels: channels, filled: Set(0..<Int(channels)))
            for firstOnly in [false, true] {
                let resampler = try XCTUnwrap(AudioResampler(inputFormat: input.format, firstChannelOnly: firstOnly))
                XCTAssertGreaterThan(AudioLevel.dBFS(AudioLevel.rms(resampler.convert(input))), -30, "\(channels) ch, firstOnly \(firstOnly)")
            }
        }
    }

    func testFirstChannelOnlyKeepsWorkingAcrossBuffers() throws {
        let input = buffer(channels: 9, filled: [0])
        let resampler = try XCTUnwrap(AudioResampler(inputFormat: input.format, firstChannelOnly: true))
        let total = (0..<10).reduce(0) { sum, _ in sum + resampler.convert(input).count }
        XCTAssertEqual(Double(total), 16_000, accuracy: 400, "1 s of input → ~1 s at 16 kHz (the converter holds back a few hundred frames)")
    }
}
