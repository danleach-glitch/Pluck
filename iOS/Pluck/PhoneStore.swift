import Combine
import PluckCore
import PluckSync
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum PhonePref {
    static let historyLimit = "historyLimit"
    static let autoDeleteHours = "autoDeleteHours"
    static let syncEnabled = "syncEnabled"
    static let onboarded = "onboarded"
    static let historyLimitChoices = [10, 25, 50, 100]
    static let autoDeleteChoices: [(hours: Int, label: String)] = [
        (0, "Never"), (1, "After 1 hour"), (24, "After 1 day"), (168, "After 7 days"), (720, "After 30 days"),
    ]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [historyLimit: 25, autoDeleteHours: 0, syncEnabled: false])
    }
}

/// The history on this iPhone or iPad, and iCloud sync with the Mac.
@MainActor
final class PhoneStore: ObservableObject {
    static let shared = PhoneStore()

    @Published private(set) var history: ClipboardHistory
    /// What Pluck last put on (or saved from) the clipboard, with the
    /// clipboard's change count then. While the count is unchanged, that copy
    /// is still on the clipboard; reading the count doesn't ask to paste.
    @Published private(set) var clipboardMark: (changeCount: Int, contentKey: String)?
    @Published private(set) var pasteboardChangeCount = UIPasteboard.general.changeCount

    let sync: CloudSync?
    private let storage: PhoneStorage?
    private let defaults = UserDefaults.standard
    private var memoryImages: [String: Data] = [:]
    private let thumbnails = NSCache<NSString, UIImage>()
    private var observer: NSObjectProtocol?
    private var pasteboardObserver: NSObjectProtocol?

    private init() {
        PhonePref.registerDefaults()
        do {
            storage = try PhoneStorage()
        } catch {
            NSLog("Pluck: can't open storage (\(error)); history won't be saved")
            storage = nil
        }
        history = ClipboardHistory(entries: storage?.load() ?? [], limit: defaults.integer(forKey: PhonePref.historyLimit))
        if let storage, let config = CloudSync.Configuration.fromInfoPlist(stateDirectory: storage.directory) {
            sync = CloudSync(configuration: config)
        } else {
            sync = nil
        }
        sync?.host = self
        takeInbox()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-PluckDemo") { addDemoCopies() }
        #endif
        deleteExpired()
        if defaults.bool(forKey: PhonePref.syncEnabled) { sync?.start() }
        pasteboardObserver = NotificationCenter.default.addObserver(forName: UIPasteboard.changedNotification, object: nil,
                                                                    queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pasteboardChangeCount = UIPasteboard.general.changeCount }
        }
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil,
                                                          queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadSettings() }
        }
    }

    /// When the app comes to the front: take in shared copies, drop expired ones, fetch from iCloud.
    func becameActive() {
        pasteboardChangeCount = UIPasteboard.general.changeCount
        takeInbox()
        deleteExpired()
        sync?.fetchNow()
    }

    // MARK: Adding

    @discardableResult
    func add(text: String, source: String? = nil) -> Bool {
        guard history.add(text, app: source) else { return false }
        save()
        return true
    }

    @discardableResult
    func add(imageData raw: Data, source: String? = nil) -> Bool {
        guard let (png, image) = PhoneImage.normalize(raw), storeImage(png, hash: image.hash),
              history.add(image: image, app: source) else { return false }
        save()
        return true
    }

    /// Copies saved by the share extension or Shortcuts while the app was closed.
    func takeInbox() {
        guard let storage else { return }
        for item in storage.takeInbox() {
            if let data = item.imageData, let (png, image) = PhoneImage.normalize(data), storeImage(png, hash: image.hash) {
                history.add(image: image, app: item.source, date: item.date)
            } else if let text = item.text {
                history.add(text, app: item.source, date: item.date)
            }
        }
        save()
    }

    /// Saves what's on the clipboard now (from the Paste button's item providers).
    func add(pasted providers: [NSItemProvider]) {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    Task { @MainActor in
                        if self.add(imageData: data, source: Self.thisDevice), let first = self.history.entries.first {
                            self.markClipboard(first)
                        }
                    }
                }
            } else if provider.canLoadObject(ofClass: String.self) {
                _ = provider.loadObject(ofClass: String.self) { text, _ in
                    guard let text else { return }
                    Task { @MainActor in
                        self.add(text: text, source: Self.thisDevice)
                        if let first = self.history.entries.first { self.markClipboard(first) }
                    }
                }
            }
        }
    }

    /// Shown as the source of copies saved on this device.
    nonisolated static let thisDevice = Source.thisDevice

    // MARK: Using

    func copy(_ entry: ClipEntry) {
        if let image = entry.image {
            guard let png = imageData(image) else { return }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            history.add(image: image, app: entry.appBundleID)
        } else {
            UIPasteboard.general.string = entry.text
            history.add(entry.text, app: entry.appBundleID)
        }
        markClipboard(entry)
        save()
    }

    func isOnClipboard(_ entry: ClipEntry) -> Bool {
        guard let mark = clipboardMark, mark.changeCount == pasteboardChangeCount else { return false }
        return mark.contentKey == entry.syncContentKey
    }

    private func markClipboard(_ entry: ClipEntry) {
        pasteboardChangeCount = UIPasteboard.general.changeCount
        clipboardMark = (pasteboardChangeCount, entry.syncContentKey)
    }

    func remove(_ entry: ClipEntry) {
        history.remove(id: entry.id)
        save()
    }

    func togglePin(_ entry: ClipEntry) {
        history.togglePin(id: entry.id)
        save()
    }

    func clearUnpinned() {
        history.clearUnpinned()
        save()
    }

    // MARK: Images

    private func storeImage(_ png: Data, hash: String) -> Bool {
        guard let storage else {
            memoryImages[hash] = png
            return true
        }
        do {
            try storage.saveImage(png, hash: hash)
            return true
        } catch {
            NSLog("Pluck: couldn't save an image: \(error)")
            return false
        }
    }

    func imageData(_ image: ClipImage) -> Data? {
        memoryImages[image.hash] ?? storage?.loadImage(hash: image.hash)
    }

    func cachedThumbnail(_ image: ClipImage) -> UIImage? {
        thumbnails.object(forKey: image.hash as NSString)
    }

    func thumbnail(_ image: ClipImage) async -> UIImage? {
        if let cached = cachedThumbnail(image) { return cached }
        let data = imageData(image)
        let thumb = await Task.detached(priority: .userInitiated) {
            data.flatMap { PhoneImage.thumbnail($0, maxPixels: 600) }.map { UIImage(cgImage: $0) }
        }.value
        if let thumb { thumbnails.setObject(thumb, forKey: image.hash as NSString) }
        return thumb
    }

    // MARK: Saving and settings

    private func save() {
        let hashes = history.imageHashes
        memoryImages = memoryImages.filter { hashes.contains($0.key) }
        if let storage {
            do {
                try storage.save(history.entries)
                storage.pruneImages(keeping: hashes)
            } catch {
                NSLog("Pluck: couldn't save history: \(error)")
            }
        }
        sync?.historyDidChange()
    }

    private func deleteExpired() {
        let hours = defaults.integer(forKey: PhonePref.autoDeleteHours)
        guard hours > 0 else { return }
        if history.removeUnpinned(olderThan: Date().addingTimeInterval(-Double(hours) * 3600)) { save() }
    }

    private func reloadSettings() {
        let limit = defaults.integer(forKey: PhonePref.historyLimit)
        if limit != history.limit {
            history = ClipboardHistory(entries: history.entries, limit: limit)
            save()
        }
        deleteExpired()
        if let sync {
            let on = defaults.bool(forKey: PhonePref.syncEnabled)
            if on, sync.status == .off { sync.start() }
            if !on, sync.status != .off { sync.stop() }
        }
    }

    /// Turns sync off and deletes the synced history from iCloud, on every device.
    func deleteCloudData() async throws {
        defaults.set(false, forKey: PhonePref.syncEnabled)
        try await sync?.deleteCloudData()
    }
}

#if DEBUG
extension PhoneStore {
    /// Sample history for screenshots: run with the -PluckDemo launch argument.
    private func addDemoCopies() {
        let now = Date()
        let samples: [(String, String, TimeInterval)] = [
            ("Thanks! I'll send the slides over before Friday.", "com.apple.mail", 3600 * 50),
            ("Wi-Fi: Larchwood-Guest · password on the fridge", "com.apple.Notes", 3600 * 26),
            ("1Z 999 AA1 01 2345 6784", "com.apple.Safari", 3600 * 3),
            ("Meet at the north entrance, 6:30. Table's under Leach.", "com.apple.MobileSMS", 3600 * 2),
            ("https://www.nps.gov/yose/planyourvisit/conditions.htm", "com.apple.Safari", 3600),
            ("14 Larch Lane, Bristol BS3 4QT", "com.apple.Notes", 1200),
            ("Gate B32, boarding 18:40", "com.apple.mail", 120),
        ]
        for (text, app, age) in samples { history.add(text, app: app, date: now.addingTimeInterval(-age)) }
        if let wifi = history.entries.first(where: { $0.text.hasPrefix("Wi-Fi") }) { history.togglePin(id: wifi.id) }
        save()
    }
}
#endif

extension PhoneStore: CloudSyncHost {
    func syncEntries() -> [ClipEntry] { history.entries }

    func syncImageData(_ image: ClipImage) -> Data? { imageData(image) }

    func syncApply(received: [ReceivedClip], removed: @escaping (ClipEntry) -> Bool) {
        var changed = false
        for clip in received {
            if let image = clip.entry.image {
                guard let png = clip.imagePNG, storeImage(png, hash: image.hash) else { continue }
            }
            changed = history.applyReceived(clip.entry) || changed
        }
        while history.removeReceived(where: removed) { changed = true }
        if changed { save() }
    }
}
