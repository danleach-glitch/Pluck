import CryptoKit
import Foundation

/// Encrypts saved copies with AES-GCM, which also detects tampering.
public enum HistoryVault {
    public static func seal(_ entries: [ClipEntry], key: SymmetricKey) throws -> Data {
        try sealData(JSONEncoder().encode(entries), key: key)
    }

    public static func open(_ data: Data, key: SymmetricKey) throws -> [ClipEntry] {
        try JSONDecoder().decode([ClipEntry].self, from: openData(data, key: key))
    }

    /// Encrypts raw bytes, such as a copied image.
    public static func sealData(_ plain: Data, key: SymmetricKey) throws -> Data {
        guard let combined = try AES.GCM.seal(plain, using: key).combined else {
            throw CocoaError(.coderInvalidValue)
        }
        return combined
    }

    public static func openData(_ data: Data, key: SymmetricKey) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }
}
