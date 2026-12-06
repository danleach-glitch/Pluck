import CloudKit
import Combine
import CryptoKit
import Foundation
import PluckCore

/// A copy received from another device, with its image if it has one.
public struct ReceivedClip {
    public var entry: ClipEntry
    public var imagePNG: Data?
}

/// The app side of sync: Pluck's history on this device.
@MainActor
public protocol CloudSyncHost: AnyObject {
    /// The history now, newest first.
    func syncEntries() -> [ClipEntry]
    /// PNG bytes of a saved image, to upload.
    func syncImageData(_ image: ClipImage) -> Data?
    /// Applies copies from other devices and removes the ones they deleted,
    /// then saves once. `removed` matches entries to remove.
    func syncApply(received: [ReceivedClip], removed: @escaping (ClipEntry) -> Bool)
}

/// Where sync stands, for Settings.
public enum SyncStatus: Equatable, Sendable {
    case off
    /// This build can't use iCloud (a self-build without the iCloud entitlement).
    case unavailable
    case noAccount
    case starting
    /// Another device made the sync key; iCloud Keychain hasn't brought it here yet.
    case waitingForKey
    /// This device's key doesn't match the one the iCloud data was sealed with.
    case keyMismatch
    case syncing
    case upToDate(Date)
    case failed(String)

    public var isRunning: Bool {
        switch self {
        case .syncing, .upToDate: true
        default: false
        }
    }
}

/// Syncs the history through the user's own iCloud (CloudKit private database)
/// with `CKSyncEngine`. Every record is sealed with the sync key before it's
/// uploaded: the record name is an HMAC of the content, the copy itself is
/// AES-GCM sealed bytes, and images are sealed files. Apple stores only those.
@MainActor
public final class CloudSync: ObservableObject {
    public struct Configuration: Sendable {
        public var containerID: String
        /// Keychain access group shared by the Mac and iOS apps (team prefix included).
        public var keychainGroup: String
        /// Where to keep the sync engine's state and the ledger.
        public var stateURL: URL

        public init(containerID: String, keychainGroup: String, stateURL: URL) {
            self.containerID = containerID
            self.keychainGroup = keychainGroup
            self.stateURL = stateURL
        }

        /// Reads `PluckSyncContainer` and `PluckSyncKeychainGroup` from Info.plist,
        /// so a fork with its own team changes them there.
        public static func fromInfoPlist(stateDirectory: URL) -> Configuration? {
            let info = Bundle.main.infoDictionary ?? [:]
            guard let container = info["PluckSyncContainer"] as? String, !container.isEmpty,
                  let group = info["PluckSyncKeychainGroup"] as? String, !group.isEmpty else { return nil }
            return Configuration(containerID: container, keychainGroup: group,
                                 stateURL: stateDirectory.appendingPathComponent("sync-state.json"))
        }
    }

    @Published public private(set) var status: SyncStatus = .off

    public weak var host: CloudSyncHost?

    private let config: Configuration
    private let zoneID = CKRecordZone.ID(zoneName: "History", ownerName: CKCurrentUserDefaultName)
    private static let clipType = "Clip"
    private static let metaType = "PluckMeta"
    private lazy var container = CKContainer(identifier: config.containerID)
    private var database: CKDatabase { container.privateCloudDatabase }

    private var engine: CKSyncEngine?
    private var engineDelegate: EngineDelegate?
    private var crypto: SyncCrypto?
    private var saved: Saved
    private var retryTask: Task<Void, Never>?
    private var startTask: Task<Void, Never>?
    /// The signed-in Apple Account's CloudKit user record name, once known.
    private var user: String?

    /// Kept on disk between launches.
    private struct Saved: Codable {
        var engineState: CKSyncEngine.State.Serialization?
        var ledger = SyncLedger()
        /// Each record's CloudKit system fields (change tag and so on), so saves don't conflict.
        var systemFields: [String: Data] = [:]
        /// Which key the ledger and engine state belong to.
        var keyFingerprint: String?
        /// Which Apple Account (CloudKit user record name) they belong to.
        var user: String?
    }

    /// Whether this build can use iCloud at all. Self-builds and Developer ID
    /// builds without the iCloud entitlement can't (and touching CloudKit
    /// there would crash), so sync stays hidden.
    public nonisolated static var isAvailableInThisBuild: Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil)
        else { return false }
        return (value as? [String])?.contains("CloudKit") ?? false
        #else
        return true
        #endif
    }

    public init(configuration: Configuration) {
        config = configuration
        saved = (try? Data(contentsOf: configuration.stateURL))
            .flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }

    // MARK: Turning on and off

    /// Starts syncing (call when the user turns sync on, and at launch if it's on).
    public func start() {
        guard Self.isAvailableInThisBuild else { status = .unavailable; return }
        guard engine == nil, startTask == nil else { return }
        status = .starting
        startTask = Task {
            defer { startTask = nil }
            do {
                try await startEngine()
            } catch is CancellationError {
                // Turned off while starting.
            } catch {
                status = .failed(Self.describe(error))
                scheduleRetry()
            }
        }
    }

    /// Stops syncing. What's in iCloud stays there, and the local history stays here.
    public func stop() {
        retryTask?.cancel()
        retryTask = nil
        startTask?.cancel()
        startTask = nil
        if let engine { Task { await engine.cancelOperations() } }
        engine = nil
        engineDelegate = nil
        crypto = nil
        status = Self.isAvailableInThisBuild ? .off : .unavailable
    }

    /// Stops syncing and deletes the synced history from iCloud and the sync
    /// key from iCloud Keychain, on every device. Local history isn't touched.
    public func deleteCloudData() async throws {
        stop()
        guard Self.isAvailableInThisBuild else { return }
        do {
            _ = try await database.modifyRecordZones(saving: [], deleting: [zoneID])
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
            // Nothing there.
        }
        if let user = try? await container.userRecordID().recordName {
            SyncKeychain.delete(group: config.keychainGroup, user: user)
        }
        SyncKeychain.delete(group: config.keychainGroup, user: nil)
        resetSaved(fingerprint: nil)
    }

    /// Asks iCloud for changes now (when the panel or app opens).
    public func fetchNow() {
        guard let engine else { return }
        Task { try? await engine.fetchChanges() }
    }

    /// Call after every change to the history; works out what to upload or delete.
    public func historyDidChange() {
        guard let engine, let crypto, let host else { return }
        let (save, delete) = saved.ledger.changes(in: host.syncEntries(), crypto: crypto)
        guard !save.isEmpty || !delete.isEmpty else { return }
        engine.state.add(pendingRecordZoneChanges:
            save.map { .saveRecord(recordID($0)) } + delete.map { .deleteRecord(recordID($0)) })
        persist()
    }

    private func startEngine() async throws {
        let account = try await container.accountStatus()
        try Task.checkCancellation()
        guard account == .available else {
            status = .noAccount
            scheduleRetry()
            return
        }
        let user = try await container.userRecordID().recordName
        try Task.checkCancellation()
        if saved.user != user {
            // Another Apple Account's state (or none yet): start this account's fresh.
            resetSaved(fingerprint: nil)
            saved.user = user
            persist()
        }
        self.user = user
        _ = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])
        try Task.checkCancellation()
        guard let crypto = try await resolveKey(user: user) else {
            try Task.checkCancellation()
            scheduleRetry()
            return
        }
        try Task.checkCancellation()
        if saved.keyFingerprint != crypto.fingerprint {
            resetSaved(fingerprint: crypto.fingerprint)
            saved.user = user
            persist()
        }
        self.crypto = crypto

        let delegate = EngineDelegate(owner: self)
        var configuration = CKSyncEngine.Configuration(database: database, stateSerialization: saved.engineState,
                                                       delegate: delegate)
        configuration.automaticallySync = true
        engineDelegate = delegate
        let engine = CKSyncEngine(configuration)
        self.engine = engine
        status = .syncing
        try await engine.fetchChanges()
        historyDidChange()
        try await engine.sendChanges()
        status = .upToDate(Date())
    }

    /// The sync key, making it if no device has yet. Nil means wait: another
    /// device made it and iCloud Keychain hasn't delivered it, or the keys differ.
    private func resolveKey(user: String) async throws -> SyncCrypto? {
        let group = config.keychainGroup
        let remote = try await fetchMetaFingerprint()
        let accountKey = try SyncKeychain.load(group: group, user: user)
        let legacyKey = try SyncKeychain.load(group: group, user: nil)
        let plan = SyncKeyPlan.decide(accountKey: accountKey.map { SyncCrypto(masterKey: $0).fingerprint },
                                      legacyKey: legacyKey.map { SyncCrypto(masterKey: $0).fingerprint },
                                      remote: remote)
        switch plan {
        case .useAccountKey:
            return accountKey.map(SyncCrypto.init(masterKey:))
        case .adoptLegacyKey:
            guard let legacyKey else { return nil }
            try SyncKeychain.store(legacyKey, group: group, user: user)
            return SyncCrypto(masterKey: legacyKey)
        case .claimAccountKey:
            guard let accountKey else { return nil }
            let crypto = SyncCrypto(masterKey: accountKey)
            return try await claimMeta(crypto) ? crypto : nil
        case .createKey:
            let crypto = SyncCrypto(masterKey: try SyncKeychain.create(group: group, user: user))
            if try await claimMeta(crypto) { return crypto }
            // Another device got there first; its key will arrive through iCloud Keychain.
            SyncKeychain.delete(group: group, user: user)
            return nil
        case .waitForKey:
            status = .waitingForKey
            return nil
        case .mismatch:
            status = .keyMismatch
            return nil
        }
    }

    private var metaID: CKRecord.ID { CKRecord.ID(recordName: "meta", zoneID: zoneID) }

    private func fetchMetaFingerprint() async throws -> String? {
        do {
            return try await database.record(for: metaID)["keyFingerprint"] as? String
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    /// Records which key seals the data. Fails (false) if another device already did.
    private func claimMeta(_ crypto: SyncCrypto) async throws -> Bool {
        let record = CKRecord(recordType: Self.metaType, recordID: metaID)
        record["keyFingerprint"] = crypto.fingerprint
        let (results, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
        switch results[metaID] {
        case .success?: return true
        case .failure(let error as CKError)? where error.code == .serverRecordChanged:
            status = .waitingForKey
            return false
        case .failure(let error)?: throw error
        case nil: return false
        }
    }

    /// Tries again later while sync is on but waiting (no account yet, key
    /// still on its way, network down).
    private func scheduleRetry() {
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, let self, self.engine == nil else { return }
            self.start()
        }
    }

    // MARK: Engine events

    fileprivate func handle(_ event: CKSyncEngine.Event) async {
        switch event {
        case .stateUpdate(let update):
            saved.engineState = update.stateSerialization
            persist()

        case .accountChange(let change):
            switch change.changeType {
            case .signIn: break
            case .signOut, .switchAccounts:
                // Another Apple Account's data must never mix with this one's.
                stop()
                resetSaved(fingerprint: nil)
                status = .noAccount
                scheduleRetry()
            @unknown default: break
            }

        case .fetchedDatabaseChanges(let changes):
            if changes.deletions.contains(where: { $0.zoneID == zoneID }) {
                // Another device deleted the iCloud data. Keep the local
                // history, start over with whatever key comes next.
                stop()
                resetSaved(fingerprint: nil)
                start()
            }

        case .fetchedRecordZoneChanges(let changes):
            receive(modifications: changes.modifications.map(\.record),
                    deletions: changes.deletions.map(\.recordID))

        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords { remember(record) }
            var retry: [CKSyncEngine.PendingRecordZoneChange] = []
            for failure in sent.failedRecordSaves {
                let id = failure.record.recordID
                switch failure.error.code {
                case .serverRecordChanged:
                    // Someone else changed it first: the later change wins.
                    if let server = failure.error.serverRecord {
                        remember(server)
                        if !receive(modifications: [server], deletions: [], onlyIfNewer: true) { retry.append(.saveRecord(id)) }
                    }
                case .zoneNotFound:
                    _ = try? await database.modifyRecordZones(saving: [CKRecordZone(zoneID: zoneID)], deleting: [])
                    retry.append(.saveRecord(id))
                case .unknownItem:
                    saved.systemFields[id.recordName] = nil
                    retry.append(.saveRecord(id))
                case .networkFailure, .networkUnavailable, .serviceUnavailable, .requestRateLimited, .zoneBusy:
                    // The engine retries these itself.
                    break
                case .quotaExceeded:
                    status = .failed("Your iCloud storage is full")
                default:
                    NSLog("Pluck: iCloud couldn't save a copy: \(failure.error)")
                }
            }
            if !retry.isEmpty { engine?.state.add(pendingRecordZoneChanges: retry) }
            Self.clearOutgoing()
            persist()

        case .willFetchChanges, .willSendChanges:
            status = .syncing
        case .didFetchChanges, .didSendChanges:
            if case .syncing = status { status = .upToDate(Date()) }

        default:
            break
        }
    }

    /// Applies records from iCloud. With `onlyIfNewer`, a record is applied only
    /// if it's a later change than this device's; returns whether all were applied.
    @discardableResult
    private func receive(modifications: [CKRecord], deletions: [CKRecord.ID], onlyIfNewer: Bool = false) -> Bool {
        guard let crypto, let host else { return false }
        var received: [ReceivedClip] = []
        var allApplied = true
        for record in modifications where record.recordType == Self.clipType {
            let name = record.recordID.recordName
            remember(record)
            guard let payload = open(record, crypto: crypto) else { continue }
            // A change this device made later (and hasn't uploaded yet) wins.
            if let mine = saved.ledger.changed(name), mine > payload.changed {
                allApplied = false
                continue
            }
            if onlyIfNewer, saved.ledger.changed(name) == nil { allApplied = false; continue }
            var png: Data?
            if payload.entry.image != nil {
                guard let file = (record["image"] as? CKAsset)?.fileURL,
                      let sealed = try? Data(contentsOf: file),
                      let data = try? crypto.open(sealed, context: name + "/image") else { continue }
                png = data
            }
            saved.ledger.noteReceived(payload.entry, recordName: name, changed: payload.changed)
            received.append(ReceivedClip(entry: payload.entry, imagePNG: png))
        }
        let removedNames = Set(deletions.map(\.recordName))
        for name in removedNames {
            saved.ledger.noteDeleted(name)
            saved.systemFields[name] = nil
        }
        if !received.isEmpty || !removedNames.isEmpty {
            host.syncApply(received: received, removed: { removedNames.contains(crypto.recordName(for: $0)) })
        }
        persist()
        return allApplied
    }

    private func open(_ record: CKRecord, crypto: SyncCrypto) -> SyncPayload? {
        let name = record.recordID.recordName
        let sealed = record["payload"] as? Data
            ?? (record["payloadFile"] as? CKAsset)?.fileURL.flatMap { try? Data(contentsOf: $0) }
        guard let sealed else { return nil }
        do {
            return try crypto.openPayload(sealed, recordName: name)
        } catch {
            NSLog("Pluck: a synced copy couldn't be opened; skipping it")
            return nil
        }
    }

    // MARK: Sending

    fileprivate func nextBatch(_ context: CKSyncEngine.SendChangesContext, engine: CKSyncEngine) async
        -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = engine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        guard !pending.isEmpty, let crypto, let host else { return nil }
        let byName = Dictionary(host.syncEntries().map { (crypto.recordName(for: $0), $0) }, uniquingKeysWith: { a, _ in a })
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { id in
            await self.makeRecord(id, entry: byName[id.recordName], crypto: crypto)
        }
    }

    /// The sealed record for an entry, or nil if it's gone (the engine then drops the change).
    private func makeRecord(_ id: CKRecord.ID, entry: ClipEntry?, crypto: SyncCrypto) -> CKRecord? {
        guard let entry else { return nil }
        let name = id.recordName
        let record = saved.systemFields[name].flatMap(Self.record(fromSystemFields:))
            ?? CKRecord(recordType: Self.clipType, recordID: id)
        do {
            let payload = SyncPayload(entry: entry, changed: saved.ledger.changed(name) ?? Date())
            let sealed = try crypto.sealPayload(payload, recordName: name)
            // A record holds up to 1 MB; very long text goes in a file instead.
            if sealed.count > 700_000 {
                record["payload"] = nil
                record["payloadFile"] = CKAsset(fileURL: try Self.writeOutgoing(sealed, name: name + "-payload"))
            } else {
                record["payload"] = sealed
                record["payloadFile"] = nil
            }
            if let image = entry.image {
                guard let png = host?.syncImageData(image) else { return nil }
                let sealedImage = try crypto.seal(png, context: name + "/image")
                record["image"] = CKAsset(fileURL: try Self.writeOutgoing(sealedImage, name: name + "-image"))
            }
            return record
        } catch {
            NSLog("Pluck: couldn't prepare a copy for iCloud: \(error)")
            return nil
        }
    }

    // MARK: Saved state

    private func recordID(_ name: String) -> CKRecord.ID { CKRecord.ID(recordName: name, zoneID: zoneID) }

    private func remember(_ record: CKRecord) {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        saved.systemFields[record.recordID.recordName] = coder.encodedData
    }

    private static func record(fromSystemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }

    private func resetSaved(fingerprint: String?) {
        saved = Saved()
        saved.keyFingerprint = fingerprint
        persist()
    }

    private func persist() {
        do {
            let dir = config.stateURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try JSONEncoder().encode(saved).write(to: config.stateURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            NSLog("Pluck: couldn't save the sync state: \(error)")
        }
    }

    // Sealed files waiting to upload. They're sealed, so a temporary folder is fine.
    private static let outgoingURL = FileManager.default.temporaryDirectory.appendingPathComponent("PluckSync", isDirectory: true)

    private static func writeOutgoing(_ data: Data, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: outgoingURL, withIntermediateDirectories: true)
        let url = outgoingURL.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func clearOutgoing() {
        try? FileManager.default.removeItem(at: outgoingURL)
    }

    private static func describe(_ error: Error) -> String {
        guard let ck = error as? CKError else { return error.localizedDescription }
        switch ck.code {
        case .networkFailure, .networkUnavailable: return "No internet connection"
        case .notAuthenticated: return "Sign in to iCloud in System Settings"
        case .quotaExceeded: return "Your iCloud storage is full"
        default: return ck.localizedDescription
        }
    }
}

/// CKSyncEngine wants a Sendable delegate; this one just hands events to the main actor.
private final class EngineDelegate: CKSyncEngineDelegate, @unchecked Sendable {
    weak var owner: CloudSync?

    init(owner: CloudSync) { self.owner = owner }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        await owner?.handle(event)
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async
        -> CKSyncEngine.RecordZoneChangeBatch? {
        await owner?.nextBatch(context, engine: syncEngine)
    }
}
