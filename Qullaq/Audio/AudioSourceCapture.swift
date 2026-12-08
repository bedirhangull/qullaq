//
//  AudioSourceCapture.swift
//  Qullaq
//

import Foundation

/// One audio source (microphone or system audio) delivering 16 kHz mono Float32 samples.
protocol AudioSourceCapture: AnyObject {
    /// 16 kHz mono Float32 samples plus the host time (`mach_absolute_time` ticks) of the
    /// capture buffer they came from, when the device reports one. Called on a background queue.
    var onSamples: (([Float], UInt64?) -> Void)? { get set }
    /// Raw RMS of each buffer (0...1 full scale, before meter scaling). Called on a background queue.
    var onLevel: ((Float) -> Void)? { get set }
    func start() throws
    func stop()
}

enum AudioCaptureError: LocalizedError {
    case microphonePermissionDenied
    case noInputDevice
    case formatUnsupported
    case engineFailed(String)
    case tapCreationFailed(OSStatus)
    case aggregateDeviceFailed(OSStatus)
    case ioProcFailed(OSStatus)
    case coreAudio(String, OSStatus)

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            return "Mikrofon izni yok. Sistem Ayarları › Gizlilik ve Güvenlik › Mikrofon'dan qullaq'a izin ver."
        case .noInputDevice:
            return "Kullanılabilir bir mikrofon bulunamadı."
        case .formatUnsupported:
            return "Ses formatı desteklenmiyor."
        case .engineFailed(let detail):
            return "Mikrofon başlatılamadı: \(detail)"
        case .tapCreationFailed(let status):
            return "Sistem sesi dinlenemedi (kod \(status)). Sistem Ayarları › Gizlilik ve Güvenlik › Ses Kaydı'ndan qullaq'a izin ver."
        case .aggregateDeviceFailed(let status):
            return "Sistem sesi için sanal cihaz oluşturulamadı (kod \(status))."
        case .ioProcFailed(let status):
            return "Sistem sesi akışı başlatılamadı (kod \(status))."
        case .coreAudio(let property, let status):
            return "Core Audio hatası (\(property), kod \(status))."
        }
    }
}
