//
//  Keychain.swift
//  Qullaq
//
//  Tiny generic-password wrapper. Tokens and API keys never go to UserDefaults.
//

import Foundation
import Security

enum KeychainAccount: String, CaseIterable {
    case linearAccessToken = "linear.accessToken"
    case linearRefreshToken = "linear.refreshToken"
    case linearTokenExpiry = "linear.tokenExpiry"
    case linearPersonalKey = "linear.personalKey"
    case linearClientSecret = "linear.clientSecret"
    case anthropicAPIKey = "anthropic.apiKey"
    /// Notion internal integration token.
    case notionToken = "notion.token"
}

enum Keychain {
    static let service = "com.qullaq.app"

    static func get(_ account: KeychainAccount) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Stores `value`, or deletes the item when `value` is nil or empty.
    static func set(_ value: String?, for account: KeychainAccount) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account.rawValue,
        ]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty, let data = value.data(using: .utf8) else { return }
        var attributes = base
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attributes as CFDictionary, nil)
    }
}
