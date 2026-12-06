import CryptoKit
import Foundation

// The parts of iCloud sync that don't need CloudKit: what a synced record
// holds, how it's named and sealed, and how changes merge into the history.
// The CloudKit side is in the PluckSync target.

/// What a synced record holds once decrypted. Apple sees only the sealed bytes.
public struct SyncPayload: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    /// The copy. Its `id` is the sending device's; receivers keep their own.
    public var entry: ClipEntry
    /// When the sending device last changed the entry (copied again, pinned or
    /// unpinned). When two devices change the same copy, the later change wins.
    public var changed: Date

    public init(entry: ClipEntry, changed: Date, version: Int = SyncPayload.currentVersion) {
        self.version = version
        self.entry = entry
        self.changed = changed
    }
}

extension ClipEntry {
    /// What makes two copies the same copy, matching how the history
    /// de-duplicates: the same text, the same image, or the same files.
    public var syncContentKey: String {
        if let image { return "image:" + image.hash }
        if let files, !files.isEmpty { return "files:" + files.joined(separator: "\n") }
        return "text:" + text
    }

    /// Whether this copy goes to other devices. Copied files don't: their paths
    /// only mean something on the Mac they came from, and their folder-access
    /// bookmarks must never leave it.
    public var syncs: Bool { !isFiles }

    /// The parts other devices need to hear about when they change.
    var syncFingerprint: String { "\(date.timeIntervalSinceReferenceDate)|\(pinned)" }
}

/// Keys for sync, all derived from one random 256-bit key that only the
/// user's devices have (it travels in iCloud Keychain, which Apple can't read).
public struct SyncCrypto: Sendable {
    private let nameKey: SymmetricKey
    private let sealKey: SymmetricKey
    /// A short, non-secret ID of the key, so devices can tell whether they hold the same one.
    public let fingerprint: String

    public init(masterKey: SymmetricKey) {
        func derive(_ info: String, _ bytes: Int = 32) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: masterKey, info: Data("pluck-sync-\(info)".utf8), outputByteCount: bytes)
        }
        nameKey = derive("record-name")
        sealKey = derive("seal")
        fingerprint = derive("fingerprint", 8).withUnsafeBytes { Self.hex($0) }
    }

    /// The record's name in iCloud. The same copy on two devices gets the same
    /// name, so they merge; without the key the name reveals nothing.
    public func recordName(for entry: ClipEntry) -> String {
        recordName(contentKey: entry.syncContentKey)
    }

    public func recordName(contentKey: String) -> String {
        "clip-" + Self.hex(HMAC<SHA256>.authenticationCode(for: Data(contentKey.utf8), using: nameKey))
    }

    /// AES-GCM, bound to the record (`context`), so sealed bytes can't be moved
    /// to another record without failing to open.
    public func seal(_ plain: Data, context: String) throws -> Data {
        guard let combined = try AES.GCM.seal(plain, using: sealKey, authenticating: Data(context.utf8)).combined else {
            throw CocoaError(.coderInvalidValue)
        }
        return combined
    }

    public func open(_ sealed: Data, context: String) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: sealKey, authenticating: Data(context.utf8))
    }

    public func sealPayload(_ payload: SyncPayload, recordName: String) throws -> Data {
        try seal(JSONEncoder().encode(payload), context: recordName)
    }

    public func openPayload(_ sealed: Data, recordName: String) throws -> SyncPayload {
        try JSONDecoder().decode(SyncPayload.self, from: open(sealed, context: recordName))
    }

    static func hex<D: Sequence>(_ bytes: D) -> String where D.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}

/// What this device last told iCloud (or heard from it) about each record.
/// Comparing it with the history says what to upload and what to delete, so
/// the history code needs no sync hooks: anything that leaves one device's
/// history (deleted, cleared, expired or pushed out by the limit) leaves all.
public struct SyncLedger: Codable, Equatable, Sendable {
    public struct Mark: Codable, Equatable, Sendable {
        public var fingerprint: String
        public var changed: Date
    }

    public private(set) var marks: [String: Mark] = [:]

    public init() {}

    /// Record names to upload and to delete since the last call, and remembers
    /// the history as it is now.
    public mutating func changes(in entries: [ClipEntry], crypto: SyncCrypto, now: Date = Date())
        -> (save: [String], delete: [String]) {
        var current: [String: Mark] = [:]
        var save: [String] = []
        for entry in entries where entry.syncs {
            let name = crypto.recordName(for: entry)
            let fp = entry.syncFingerprint
            if let old = marks[name], old.fingerprint == fp {
                current[name] = old
            } else {
                current[name] = Mark(fingerprint: fp, changed: now)
                save.append(name)
            }
        }
        let delete = marks.keys.filter { current[$0] == nil }.sorted()
        marks = current
        return (save, delete)
    }

    /// When this device last changed the record, for the payload it uploads.
    public func changed(_ recordName: String) -> Date? { marks[recordName]?.changed }

    /// Records an entry as received, so it isn't sent back.
    public mutating func noteReceived(_ entry: ClipEntry, recordName: String, changed: Date) {
        marks[recordName] = Mark(fingerprint: entry.syncFingerprint, changed: changed)
    }

    public mutating func noteDeleted(_ recordName: String) {
        marks[recordName] = nil
    }

    /// Forgets everything, e.g. after the iCloud data was deleted.
    public mutating func reset() { marks = [:] }
}

extension ClipboardHistory {
    /// Applies a copy received from another device. A copy already in the
    /// history (same text or image) takes the received date and pin and keeps
    /// its local ID; a new one is added. Then the history is put back in date
    /// order and trimmed to the limit. Returns true if anything changed.
    @discardableResult
    public mutating func applyReceived(_ received: ClipEntry) -> Bool {
        guard received.syncs else { return false }
        var list = entries
        let key = received.syncContentKey
        if let i = list.firstIndex(where: { $0.syncContentKey == key }) {
            let old = list[i]
            guard old.date != received.date || old.pinned != received.pinned else { return false }
            list[i].date = received.date
            list[i].pinned = received.pinned
            list[i].appBundleID = received.appBundleID ?? old.appBundleID
        } else {
            var new = received
            new.id = UUID()
            list.append(new)
        }
        // Newest first; ties keep their current order.
        let sorted = list.enumerated()
            .sorted { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }
            .map(\.element)
        self = ClipboardHistory(entries: sorted, limit: limit)
        return true
    }

    /// Removes the copy another device deleted. Returns true if it was here.
    @discardableResult
    public mutating func removeReceived(where matches: (ClipEntry) -> Bool) -> Bool {
        guard let entry = entries.first(where: matches) else { return false }
        remove(id: entry.id)
        return true
    }
}

/// What to do about the sync key when sync starts, from the fingerprints of the
/// keys this device holds and the one recorded in iCloud. Each Apple Account
/// has its own key, so a device that switches accounts never seals one
/// account's copies with the other's key.
public enum SyncKeyPlan: Equatable, Sendable {
    /// This account's key matches iCloud: sync.
    case useAccountKey
    /// The key from before keys were per account matches iCloud: use it and file it under this account.
    case adoptLegacyKey
    /// This device has the account's key and iCloud has none yet: record it.
    case claimAccountKey
    /// No device has made a key for this account: make one and record it.
    case createKey
    /// iCloud has a key this device doesn't (yet): wait for iCloud Keychain.
    case waitForKey
    /// This device's key for the account differs from iCloud's.
    case mismatch

    public static func decide(accountKey: String?, legacyKey: String?, remote: String?) -> SyncKeyPlan {
        if let accountKey {
            guard let remote else { return .claimAccountKey }
            return accountKey == remote ? .useAccountKey : .mismatch
        }
        guard let remote else {
            // An old key with nothing in iCloud may belong to another Apple
            // Account (or to data since deleted): never reuse it, start fresh.
            return .createKey
        }
        return legacyKey == remote ? .adoptLegacyKey : .waitForKey
    }
}
