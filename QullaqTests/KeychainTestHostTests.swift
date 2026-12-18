//
//  KeychainTestHostTests.swift
//  QullaqTests
//
//  The test host must never touch the user's keychain (each rebuild is a new ad-hoc signature,
//  so macOS asks for access on every run; a test must not read or overwrite real tokens).
//

import XCTest
@testable import Qullaq

final class KeychainTestHostTests: XCTestCase {
    func testKeychainIsDisabledInTheTestHost() {
        XCTAssertTrue(Keychain.isDisabled)
    }

    func testReadsReturnNothingInTheTestHost() {
        // No set() here: without the guard it would delete the user's real token.
        for account in KeychainAccount.allCases {
            XCTAssertNil(Keychain.get(account), account.rawValue)
        }
    }
}
