import AppKit
import Combine
import PluckCore
import PluckSync

/// App state the history panel and Settings share: saved copies, on/off,
/// exclusions, and which app the user is working in.
@MainActor
final class PluckStore: ObservableObject {
    @Published private(set) var history: ClipboardHistory
    @Published private(set) var enabled: Bool
    @Published private(set) var exclusions: AppExclusions
    @Published private(set) var accessibilityAllowed = AXIsProcessTrusted()
    /// The last app other than Pluck that was frontmost: where copies come from
    /// and what "Disable in…" refers to.
    @Published private(set) var targetApp: NSRunningApplication?

    /// Called after Pluck itself writes to the clipboard, so that write isn't recorded twice.
    var afterPasteboardWrite: () -> Void = {}
    /// The image last saved from (or put on) the clipboard, with the clipboard's
    /// change count then. Lets the panel mark it without re-reading the image.
    private(set) var clipboardImage: (changeCount: Int, hash: String)?

    private let defaults = UserDefaults.standard
    private let storage: HistoryStorage?
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?
    private var ticks = 0
    /// Image bytes, when the Keychain can't be read and nothing goes to disk.
    private var memoryImages: [String: Data] = [:]
    /// Sandbox only: files whose access is on while they're on the clipboard.
    private var fileAccess: [URL] = []
    /// Copied files macOS won't let Pluck reach, so it can't paste them back.
    /// Rows for them offer a link to Files & Folders settings.
    @Published private(set) var deniedFiles: Set<String> = []
    private let thumbnails = NSCache<NSString, NSImage>()
    /// iCloud sync, if this build has the iCloud entitlement (release builds do;
    /// self-builds usually don't).
    let sync: CloudSync?

    init() {
        do {
            storage = try HistoryStorage()
        } catch {
            NSLog("Pluck: can't read the history key from the Keychain (\(error)); history won't be saved")
            storage = nil
        }
        let limit = defaults.integer(forKey: Pref.historyLimit)
        if let saved = storage?.load() {
            history = ClipboardHistory(entries: saved, limit: limit)
        } else if let data = defaults.data(forKey: Pref.entries),
                  let entries = try? JSONDecoder().decode([ClipEntry].self, from: data) {
            // Earlier builds saved history unencrypted in preferences.
            history = ClipboardHistory(entries: entries, limit: limit)
        } else {
            history = ClipboardHistory(legacyItems: defaults.stringArray(forKey: Pref.legacyHistory) ?? [], limit: limit)
        }
        enabled = defaults.bool(forKey: Pref.enabled)
        exclusions = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        targetApp = Self.externalFrontmostApp()
        if CloudSync.isAvailableInThisBuild, let storage,
           let config = CloudSync.Configuration.fromInfoPlist(stateDirectory: storage.fileURL.deletingLastPathComponent()) {
            sync = CloudSync(configuration: config)
        } else {
            sync = nil
        }
        sync?.host = self
        deleteExpired()
        save()
        if defaults.bool(forKey: Pref.syncEnabled) { sync?.start() }

        observers.append(NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadSettings() }
            })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    if let app, Self.isUserApp(app) { self?.targetApp = app }
                }
            })
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let allowed = AXIsProcessTrusted()
                if allowed != self.accessibilityAllowed { self.accessibilityAllowed = allowed }
                self.ticks += 1
                if self.ticks % 60 == 0 { self.deleteExpired() }
            }
        }
    }

    // MARK: History

    /// Saves a new clipboard text, unless it came from an excluded app.
    func record(_ text: String) {
        let source = Self.externalFrontmostApp()?.bundleIdentifier ?? targetApp?.bundleIdentifier
        guard !exclusions.isExcluded(source) else { return }
        guard history.add(text, app: source) else { return }
        save()
    }

    /// Saves copied files (Finder copies and the like), unless they came from an excluded app.
    func record(files: [URL]) {
        let source = Self.externalFrontmostApp()?.bundleIdentifier ?? targetApp?.bundleIdentifier
        guard !exclusions.isExcluded(source) else { return }
        let bookmarks = FileAccess.request(files) { [weak self] refused in
            self?.deniedFiles.formUnion(refused)
        }
        guard history.addFiles(files.map(\.path), bookmarks: bookmarks, app: source) else { return }
        save()
    }

    /// Saves a copied image, unless it came from an excluded app. Converting
    /// and hashing a big image takes a moment, so it's done off the main thread.
    func recordImage(_ raw: Data) {
        let source = Self.externalFrontmostApp()?.bundleIdentifier ?? targetApp?.bundleIdentifier
        guard !exclusions.isExcluded(source) else { return }
        let changeCount = NSPasteboard.general.changeCount
        Task {
            let result = await Task.detached(priority: .userInitiated) { ClipboardImage.normalize(raw) }.value
            guard let (png, image) = result else { return }
            clipboardImage = (changeCount, image.hash)
            guard storeImage(png, hash: image.hash), history.add(image: image, app: source) else { return }
            save()
        }
    }

    /// Writes the image file before the history refers to it.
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

    /// A small version of a saved image for the panel. Decrypted and decoded off the main thread.
    func thumbnail(_ image: ClipImage) async -> NSImage? {
        let key = image.hash as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        let memory = memoryImages[image.hash]
        let storage = storage
        let thumb = await Task.detached(priority: .userInitiated) {
            (memory ?? storage?.loadImage(hash: image.hash)).flatMap { ClipboardImage.thumbnail($0, maxPixels: 400) }
        }.value
        if let thumb { thumbnails.setObject(thumb, forKey: key) }
        return thumb
    }

    func cachedThumbnail(_ image: ClipImage) -> NSImage? {
        thumbnails.object(forKey: image.hash as NSString)
    }

    /// Puts an entry back on the clipboard and moves it to the top. Files go back
    /// the way Finder copies them: file URLs, so pasting in Finder copies the
    /// files, plus their names as text for pasting into a text field.
    func copy(_ entry: ClipEntry) {
        let pb = NSPasteboard.general
        if let image = entry.image {
            guard let png = imageData(image) else {
                NSLog("Pluck: a saved image is missing; removing it from history")
                remove(entry)
                return
            }
            ClipboardImage.write(png, to: pb)
            clipboardImage = (pb.changeCount, image.hash)
            afterPasteboardWrite()
            history.add(image: image, app: entry.appBundleID)
        } else if let files = entry.files, !files.isEmpty {
            FileAccess.end(fileAccess)
            fileAccess = FileAccess.begin(entry.fileBookmarks)
            pb.clearContents()
            pb.writeObjects(Self.fileItems(files, names: entry.text))
            afterPasteboardWrite()
            history.addFiles(files, app: entry.appBundleID)
        } else {
            pb.clearContents()
            pb.setString(entry.text, forType: .string)
            afterPasteboardWrite()
            history.add(entry.text, app: entry.appBundleID)
        }
        save()
    }

    /// Checks denied files again, in case access was turned on in System Settings.
    /// Those folders have already been asked about, so this never prompts.
    func recheckDeniedFiles() {
        let paths = deniedFiles
        guard !paths.isEmpty else { return }
        Task {
            let still = await Task.detached(priority: .utility) { paths.filter(FileAccess.isDenied) }.value
            if still != deniedFiles { deniedFiles = Set(still) }
        }
    }

    /// One pasteboard item per file, as Finder writes them: the file URL, plus
    /// the names as text on the first item for pasting into a text field.
    private static func fileItems(_ paths: [String], names: String) -> [NSPasteboardItem] {
        paths.enumerated().map { i, path in
            let item = NSPasteboardItem()
            item.setString(URL(fileURLWithPath: path).absoluteString, forType: .fileURL)
            if i == 0 { item.setString(names, forType: .string) }
            return item
        }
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

    /// Writes history encrypted. Once that works, any unencrypted copy left in
    /// preferences by an earlier build is removed.
    private func save() {
        let hashes = history.imageHashes
        memoryImages = memoryImages.filter { hashes.contains($0.key) }
        guard let storage else { return }
        do {
            try storage.save(history.entries)
            storage.pruneImages(keeping: hashes)
            if defaults.object(forKey: Pref.entries) != nil || defaults.object(forKey: Pref.legacyHistory) != nil {
                defaults.removeObject(forKey: Pref.entries)
                defaults.removeObject(forKey: Pref.legacyHistory)
            }
        } catch {
            NSLog("Pluck: couldn't save history: \(error)")
        }
        sync?.historyDidChange()
    }

    /// Auto-delete: drops unpinned copies older than the Settings choice.
    private func deleteExpired() {
        let hours = defaults.integer(forKey: Pref.autoDeleteHours)
        guard hours > 0 else { return }
        if history.removeUnpinned(olderThan: Date().addingTimeInterval(-Double(hours) * 3600)) {
            save()
        }
    }

    // MARK: Settings

    func setEnabled(_ on: Bool) { defaults.set(on, forKey: Pref.enabled) }

    func toggleExclusion(_ bundleID: String) {
        var updated = exclusions
        updated.toggle(bundleID)
        defaults.set(updated.bundleIDs, forKey: Pref.excludedApps)
    }

    private func reloadSettings() {
        let on = defaults.bool(forKey: Pref.enabled)
        if on != enabled { enabled = on }
        let ex = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        if ex != exclusions { exclusions = ex }
        let limit = defaults.integer(forKey: Pref.historyLimit)
        if limit != history.limit {
            history = ClipboardHistory(entries: history.entries, limit: limit)
            save()
        }
        deleteExpired()
        if let sync {
            let syncOn = defaults.bool(forKey: Pref.syncEnabled)
            if syncOn, sync.status == .off { sync.start() }
            if !syncOn, sync.status != .off { sync.stop() }
        }
    }

    private static func externalFrontmostApp() -> NSRunningApplication? {
        NSWorkspace.shared.frontmostApplication.flatMap { isUserApp($0) ? $0 : nil }
    }

    /// A regular app with a Dock icon, other than Pluck (skips loginwindow and the like).
    private static func isUserApp(_ app: NSRunningApplication) -> Bool {
        app.activationPolicy == .regular && app.bundleIdentifier != nil
            && app.bundleIdentifier != Bundle.main.bundleIdentifier
    }
}

// MARK: - iCloud sync

extension PluckStore: CloudSyncHost {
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

    /// Turns sync off and deletes the synced history from iCloud (on every
    /// device). The history on this Mac stays.
    func deleteCloudData() async throws {
        defaults.set(false, forKey: Pref.syncEnabled)
        try await sync?.deleteCloudData()
    }
}
