import CryptoKit
import Foundation
import ImageIO
import PluckCore
import Security
import UniformTypeIdentifiers

/// Pluck's files on iPhone and iPad, in the app group so the share extension
/// can reach them. Like the Mac: history sealed with AES-GCM, each image in its
/// own sealed file, and a random key in the Keychain that never leaves the device.
/// The share extension can't touch the history itself, so it drops sealed
/// copies in `inbox/` and the app takes them in when it opens.
struct PhoneStorage {
    let directory: URL
    var historyURL: URL { directory.appendingPathComponent("history.sealed") }
    var imagesURL: URL { directory.appendingPathComponent("images", isDirectory: true) }
    var inboxURL: URL { directory.appendingPathComponent("inbox", isDirectory: true) }
    private let key: SymmetricKey

    enum Failure: Error { case noAppGroup }

    init() throws {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let groupID = info["PluckAppGroup"] as? String,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
        else { throw Failure.noAppGroup }
        key = try LocalKey.loadOrCreate(group: info["PluckSyncKeychainGroup"] as? String)
        directory = container.appendingPathComponent("Pluck", isDirectory: true)
        let fm = FileManager.default
        for dir in [directory, imagesURL, inboxURL] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var dir = directory
        try? dir.setResourceValues(values)
    }

    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: History

    func load() -> [ClipEntry]? {
        guard let data = try? Data(contentsOf: historyURL) else { return nil }
        do {
            return try HistoryVault.open(data, key: key)
        } catch {
            NSLog("Pluck: saved history can't be decrypted; moving it aside")
            let aside = historyURL.deletingPathExtension().appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: aside)
            try? FileManager.default.moveItem(at: historyURL, to: aside)
            return nil
        }
    }

    func save(_ entries: [ClipEntry]) throws {
        try write(HistoryVault.seal(entries, key: key), to: historyURL)
    }

    // MARK: Images

    private func imageURL(_ hash: String) -> URL {
        imagesURL.appendingPathComponent(hash).appendingPathExtension("sealed")
    }

    func saveImage(_ png: Data, hash: String) throws {
        let url = imageURL(hash)
        guard !FileManager.default.fileExists(atPath: url.path) else { return }
        try write(HistoryVault.sealData(png, key: key), to: url)
    }

    func loadImage(hash: String) -> Data? {
        guard let data = try? Data(contentsOf: imageURL(hash)) else { return nil }
        return try? HistoryVault.openData(data, key: key)
    }

    func pruneImages(keeping hashes: Set<String>) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: imagesURL, includingPropertiesForKeys: nil) else { return }
        for file in files where !hashes.contains(file.deletingPathExtension().lastPathComponent) {
            try? fm.removeItem(at: file)
        }
    }

    // MARK: Inbox (from the share extension and Shortcuts)

    struct InboxItem: Codable {
        var text: String?
        /// Image bytes in any format; the app converts them to PNG.
        var imageData: Data?
        var source: String?
        var date: Date
    }

    func addToInbox(_ item: InboxItem) throws {
        let data = try HistoryVault.sealData(JSONEncoder().encode(item), key: key)
        try write(data, to: inboxURL.appendingPathComponent(UUID().uuidString).appendingPathExtension("sealed"))
    }

    /// Everything waiting in the inbox, oldest first. Removes what it returns.
    func takeInbox() -> [InboxItem] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: inboxURL, includingPropertiesForKeys: nil) else { return [] }
        var items: [InboxItem] = []
        for file in files {
            if let data = try? Data(contentsOf: file),
               let plain = try? HistoryVault.openData(data, key: key),
               let item = try? JSONDecoder().decode(InboxItem.self, from: plain) {
                items.append(item)
            }
            try? fm.removeItem(at: file)
        }
        return items.sorted { $0.date < $1.date }
    }
}

/// This device's history key. Shared with the share extension through the
/// keychain access group; never synced.
enum LocalKey {
    private static let service = "com.danleach.Pluck"
    private static let account = "history-encryption-key"

    static func loadOrCreate(group: String?) throws -> SymmetricKey {
        var base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: false,
        ]
        if let group { base[kSecAttrAccessGroup as String] = group }
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, data.count == 32 {
            return SymmetricKey(data: data)
        }
        guard status == errSecItemNotFound else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        let key = SymmetricKey(size: .bits256)
        var add = base
        add[kSecAttrLabel as String] = "Pluck history encryption key"
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecValueData as String] = key.withUnsafeBytes { Data($0) }
        let addStatus = SecItemAdd(add as CFDictionary, nil)
        guard addStatus == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus)) }
        return key
    }
}

/// Turning pasted or shared images into the PNG Pluck saves.
enum PhoneImage {
    /// Same cap as the Mac.
    static let maxBytes = 40 * 1024 * 1024

    /// PNG bytes plus a description for the history. Converts JPEG, HEIC and the like.
    static func normalize(_ raw: Data) -> (png: Data, image: ClipImage)? {
        guard let source = CGImageSourceCreateWithData(raw as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let isPNG = raw.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let png: Data
        if isPNG {
            png = raw
        } else {
            let out = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(dest, cg, nil)
            guard CGImageDestinationFinalize(dest) else { return nil }
            png = out as Data
        }
        guard png.count <= maxBytes else { return nil }
        let hash = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        return (png, ClipImage(hash: hash, width: cg.width, height: cg.height, byteCount: png.count))
    }

    static func thumbnail(_ data: Data, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }
}
