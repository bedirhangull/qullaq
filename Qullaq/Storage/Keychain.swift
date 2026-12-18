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

    /// The unit-test host never reads or writes the user's keychain. The app launches inside the
    /// tests and its views ask for tokens (the boot animation shows home, which checks Linear);
    /// every rebuilt test host has a new ad-hoc signature, so macOS asked for keychain access
    /// on every test run (2026-12-07).
    static let isDisabled = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    static func get(_ account: KeychainAccount) -> String? {
        guard !isDisabled else { return nil }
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
        guard !isDisabled else { return }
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
