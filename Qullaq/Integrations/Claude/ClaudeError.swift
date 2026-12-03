//
//  ClaudeError.swift
//  Qullaq
//

import Foundation

enum ClaudeError: LocalizedError, Equatable {
    case cliMissing
    case notLoggedIn
    case missingAPIKey
    case timeout
    case cliFailed(String)
    case http(Int, String)
    case refusal(String?)
    case truncated
    case invalidResponse(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .cliMissing:
            return "Claude Code bulunamadı. `claude` komutunu kur (claude.com/claude-code) ya da ayarlardan API anahtarı moduna geç."
        case .notLoggedIn:
            return "Claude Code'da oturum açık değil. Ayarlar → Claude → Giriş yap."
        case .missingAPIKey:
            return "Claude API anahtarı yok. Ayarlardan bir anahtar gir ya da terminalde `ant auth login` çalıştır."
        case .timeout:
            return "Claude 10 dakika içinde yanıt vermedi."
        case .cliFailed(let message):
            return "Claude Code hata verdi: \(message)"
        case .http(let status, let message):
            switch status {
            case 401: return "Claude API anahtarı geçersiz (401)."
            case 403: return "Claude API bu isteğe izin vermedi (403): \(message)"
            case 429: return "Claude hız sınırına takıldı (429). Biraz sonra tekrar dene."
            case 500...599: return "Claude servisi şu an yanıt veremiyor (\(status)). Biraz sonra tekrar dene."
            default: return "Claude API hatası (\(status)): \(message)"
            }
        case .refusal(let category):
            if let category { return "Claude bu isteği yanıtlamayı reddetti (\(category))." }
            return "Claude bu isteği yanıtlamayı reddetti."
        case .truncated:
            return "Claude'un yanıtı uzunluk sınırında kesildi."
        case .invalidResponse(let detail):
            return "Claude'dan beklenmeyen yanıt: \(detail)"
        case .network(let message):
            return "Claude'a bağlanılamadı: \(message)"
        }
    }
}

/// Serializes a JSON schema deterministically (sorted keys) so identical schemas stay cache-friendly.
enum JSONSchemaEncoding {
    static func data(_ schema: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: schema, options: [.sortedKeys])
    }

    static func string(_ schema: [String: Any]) throws -> String {
        String(decoding: try data(schema), as: UTF8.self)
    }

    /// Pulls the first top-level JSON object out of free text (fenced or not).
    static func extractJSONObject(from text: String) -> Data? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = trimmed.data(using: .utf8), (try? JSONSerialization.jsonObject(with: data)) is [String: Any] {
            return data
        }
        guard let start = trimmed.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var index = start
        while index < trimmed.endIndex {
            let char = trimmed[index]
            if inString {
                if escaped { escaped = false }
                else if char == "\\" { escaped = true }
                else if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "{": depth += 1
                case "}":
                    depth -= 1
                    if depth == 0 {
                        let candidate = String(trimmed[start...index])
                        if let data = candidate.data(using: .utf8),
                           (try? JSONSerialization.jsonObject(with: data)) is [String: Any] {
                            return data
                        }
                        return nil
                    }
                default: break
                }
            }
            index = trimmed.index(after: index)
        }
        return nil
    }
}
