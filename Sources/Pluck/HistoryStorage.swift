import CryptoKit
import Foundation
import Security
import PluckCore

/// Saves history encrypted in Application Support. The key is a random 256-bit
/// key kept in the login Keychain, readable only by Pluck's signed build.
/// If the key can't be read, nothing is written to disk (history stays in memory).
struct HistoryStorage {
    let fileURL: URL
    /// Copied images, one encrypted file each, named by the image's hash.
    let imagesURL: URL
    private let key: SymmetricKey

    init() throws {
        key = try KeychainKey.loadOrCreate()
        let fm = FileManager.default
        var dir = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Pluck", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // The key never leaves this Mac, so a backup copy would be unreadable anyway.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        fileURL = dir.appendingPathComponent("history.sealed")
        imagesURL = dir.appendingPathComponent("images", isDirectory: true)
        try fm.createDirectory(at: imagesURL, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    var exists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    /// Nil if there's no file. If the file can't be decrypted (for example the
    /// Keychain key was deleted), it's moved aside rather than overwritten.
    func load() -> [ClipEntry]? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        do {
            return try HistoryVault.open(data, key: key)
        } catch {
            NSLog("Pluck: saved history can't be decrypted; moving it aside")
            let aside = fileURL.deletingPathExtension().appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            return nil
        }
    }

    func save(_ entries: [ClipEntry]) throws {
        let sealed = try HistoryVault.seal(entries, key: key)
        try sealed.write(to: fileURL, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    // MARK: Images

    private func imageURL(_ hash: String) -> URL {
        imagesURL.appendingPathComponent(hash).appendingPathExtension("sealed")
    }

    func saveImage(_ png: Data, hash: String) throws {
        let url = imageURL(hash)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try HistoryVault.sealData(png, key: key).write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    func loadImage(hash: String) -> Data? {
        guard let data = try? Data(contentsOf: imageURL(hash)) else { return nil }
        return try? HistoryVault.openData(data, key: key)
    }

    /// Deletes saved images the history no longer refers to.
    func pruneImages(keeping hashes: Set<String>) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: imagesURL, includingPropertiesForKeys: nil) else { return }
        for file in files where !hashes.contains(file.deletingPathExtension().lastPathComponent) {
            try? fm.removeItem(at: file)
        }
    }
}

enum KeychainKey {
    private static let service = "com.danleach.Pluck"
    private static let account = "history-encryption-key"

    static func loadOrCreate() throws -> SymmetricKey {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        // Only make a new key when there's none. Any other failure (a locked
        // Keychain, say) must not replace the key that existing history needs.
        guard status == errSecItemNotFound else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrLabel as String: "Pluck history encryption key",
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: data,
        ]
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
        }
        return key
    }
}
