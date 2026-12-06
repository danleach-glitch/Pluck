import CryptoKit
import Foundation

/// Encrypts saved copies with AES-GCM, which also detects tampering.
public enum HistoryVault {
    public static func seal(_ entries: [ClipEntry], key: SymmetricKey) throws -> Data {
        let plain = try JSONEncoder().encode(entries)
        guard let combined = try AES.GCM.seal(plain, using: key).combined else {
            throw CocoaError(.coderInvalidValue)
        }
        return combined
    }

    public static func open(_ data: Data, key: SymmetricKey) throws -> [ClipEntry] {
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
        return try JSONDecoder().decode([ClipEntry].self, from: plain)
    }
}
