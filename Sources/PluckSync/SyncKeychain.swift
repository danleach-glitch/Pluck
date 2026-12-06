import CryptoKit
import Foundation
import Security

/// The sync key: a random 256-bit key kept in iCloud Keychain, so every
/// device signed in to the same Apple Account gets it, and Apple can't read it.
/// It's separate from each device's local history key, which never leaves the device.
/// Each Apple Account has its own key, filed under its CloudKit user record
/// name; `user: nil` is the single key from before that (see `SyncKeyPlan`).
enum SyncKeychain {
    private static let service = "com.danleach.Pluck.sync"
    private static let legacyAccount = "sync-key"

    private static func baseQuery(group: String, user: String?) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: user.map { "sync-key-" + $0 } ?? legacyAccount,
            kSecAttrAccessGroup as String: group,
            kSecAttrSynchronizable as String: true,
            // Synced items live in the data protection keychain on macOS too.
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    /// The key, or nil if this device doesn't have it (yet).
    static func load(group: String, user: String?) throws -> SymmetricKey? {
        var query = baseQuery(group: group, user: user)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data, data.count == 32 else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return SymmetricKey(data: data)
    }

    static func create(group: String, user: String) throws -> SymmetricKey {
        try store(SymmetricKey(size: .bits256), group: group, user: user)
    }

    /// Files a key under an account (used to move the legacy key over).
    @discardableResult
    static func store(_ key: SymmetricKey, group: String, user: String) throws -> SymmetricKey {
        var add = baseQuery(group: group, user: user)
        add[kSecAttrLabel as String] = "Pluck sync key"
        // The ThisDeviceOnly classes can't sync.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return key
    }

    static func delete(group: String, user: String?) {
        SecItemDelete(baseQuery(group: group, user: user) as CFDictionary)
    }
}
