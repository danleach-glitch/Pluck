import CryptoKit
import Foundation
import Testing
@testable import PluckCore

@Suite struct HistoryVaultTests {
    private let entries = [
        ClipEntry(text: "secret token abc123", date: Date(timeIntervalSince1970: 1_000), appBundleID: "x", pinned: true),
        ClipEntry(text: "hello", date: Date(timeIntervalSince1970: 2_000)),
    ]

    @Test func roundTrips() throws {
        let key = SymmetricKey(size: .bits256)
        let sealed = try HistoryVault.seal(entries, key: key)
        #expect(try HistoryVault.open(sealed, key: key) == entries)
    }

    @Test func sealedDataDoesNotContainPlaintext() throws {
        let sealed = try HistoryVault.seal(entries, key: SymmetricKey(size: .bits256))
        #expect(sealed.range(of: Data("secret token".utf8)) == nil)
    }

    @Test func wrongKeyFails() throws {
        let sealed = try HistoryVault.seal(entries, key: SymmetricKey(size: .bits256))
        #expect(throws: (any Error).self) { try HistoryVault.open(sealed, key: SymmetricKey(size: .bits256)) }
    }

    @Test func tamperedDataFails() throws {
        let key = SymmetricKey(size: .bits256)
        var sealed = try HistoryVault.seal(entries, key: key)
        sealed[sealed.count / 2] ^= 0xFF
        #expect(throws: (any Error).self) { try HistoryVault.open(sealed, key: key) }
    }
}
