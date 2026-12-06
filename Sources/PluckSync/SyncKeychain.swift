import CryptoKit
import Foundation
import Security

/// The sync key: a random 256-bit key kept in iCloud Keychain, so every
/// device signed in to the same Apple Account gets it, and Apple can't read it.
/// It's separate from each device's local history key, which never leaves the device.
enum SyncKeychain {
    private static let service = "com.danleach.Pluck.sync"
    private static let account = "sync-key"

    private static func baseQuery(group: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: group,
            kSecAttrSynchronizable as String: true,
            // Synced items live in the data protection keychain on macOS too.
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    /// The key, or nil if this device doesn't have it (yet).
    static func load(group: String) throws -> SymmetricKey? {
        var query = baseQuery(group: group)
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

    static func create(group: String) throws -> SymmetricKey {
        let key = SymmetricKey(size: .bits256)
        var add = baseQuery(group: group)
        add[kSecAttrLabel as String] = "Pluck sync key"
        // The ThisDeviceOnly classes can't sync.
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return key
    }

    static func delete(group: String) {
        SecItemDelete(baseQuery(group: group) as CFDictionary)
    }
}
