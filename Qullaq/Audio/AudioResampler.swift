//
//  AudioResampler.swift
//  Qullaq
//
//  Any PCM format -> 16 kHz mono Float32, the input Whisper expects.
//

import AVFoundation

final class AudioResampler {
    static let targetSampleRate: Double = 16_000
    static let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatFloat32,
        sampleRate: targetSampleRate,
        channels: 1,
        interleaved: false
    )!

    private let converter: AVAudioConverter
    private let inputFormat: AVAudioFormat
    /// Set when only channel 0 is converted: a mono format at the input rate to copy it into.
    private let firstChannelFormat: AVAudioFormat?

    /// `firstChannelOnly`: convert channel 0 alone instead of mixing every channel. With voice
    /// processing the input node hands over several discrete channels (9 on a MacBook Pro), the
    /// echo-cancelled voice on channel 0; AVAudioConverter turns a discrete multichannel layout
    /// into silence whether or not it downmixes, so "Ortamı dinle" with echo cancellation on
    /// produced no text at all (2026-12-07).
    init?(inputFormat: AVAudioFormat, firstChannelOnly: Bool = false) {
        let source: AVAudioFormat
        if firstChannelOnly, inputFormat.channelCount > 1 {
            guard let mono = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: inputFormat.sampleRate, channels: 1, interleaved: false
            ), inputFormat.commonFormat == .pcmFormatFloat32, !inputFormat.isInterleaved else { return nil }
            source = mono
            firstChannelFormat = mono
        } else {
            source = inputFormat
            firstChannelFormat = nil
        }
        guard let converter = AVAudioConverter(from: source, to: Self.targetFormat) else { return nil }
        // Mix all channels into mono instead of keeping only the first one.
        converter.downmix = true
        self.converter = converter
        self.inputFormat = inputFormat
    }

    /// Converts one buffer. Not thread-safe: call from a single queue.
    func convert(_ buffer: AVAudioPCMBuffer) -> [Float] {
        guard buffer.frameLength > 0 else { return [] }
        let buffer = firstChannelFormat.flatMap { Self.firstChannel(of: buffer, as: $0) } ?? buffer
        let ratio = Self.targetSampleRate / inputFormat.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: Self.targetFormat, frameCapacity: capacity) else { return [] }

        var consumed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }

        guard status != .error, error == nil, output.frameLength > 0, let channel = output.floatChannelData?[0] else {
            return []
        }
        return Array(UnsafeBufferPointer(start: channel, count: Int(output.frameLength)))
    }

    /// Channel 0 of a deinterleaved Float32 buffer as a mono buffer.
    private static func firstChannel(of buffer: AVAudioPCMBuffer, as format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let source = buffer.floatChannelData?[0],
              let mono = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
              let target = mono.floatChannelData?[0] else { return nil }
        mono.frameLength = buffer.frameLength
        target.update(from: source, count: Int(buffer.frameLength))
        return mono
    }
}
