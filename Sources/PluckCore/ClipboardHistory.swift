import Foundation

/// A copied image. The pixels are saved separately (see `ImageFiles`); the
/// history only keeps this description of them.
public struct ClipImage: Codable, Equatable, Hashable, Sendable {
    /// SHA-256 of the PNG data, in hex. Names the saved file and finds duplicates.
    public var hash: String
    public var width: Int
    public var height: Int
    public var byteCount: Int

    public init(hash: String, width: Int, height: Int, byteCount: Int) {
        self.hash = hash
        self.width = width
        self.height = height
        self.byteCount = byteCount
    }

    /// "1,280 × 800"
    public var dimensions: String {
        let f = { (n: Int) in n.formatted(.number.locale(Locale(identifier: "en_US"))) }
        return "\(f(width)) × \(f(height))"
    }
}

/// One saved copy: text, an image (then `text` is empty), or files copied in
/// Finder or any app that copies files.
public struct ClipEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// The text. For a file copy, the file names, one per line, so search and
    /// the panel have something to show.
    public var text: String
    public var date: Date
    /// The app that was frontmost when the text was copied, if known.
    public var appBundleID: String?
    public var pinned: Bool
    public var image: ClipImage?
    /// Absolute paths of copied files, in order. Nil unless this is a file copy.
    public var files: [String]?
    /// Security-scoped bookmarks for `files`, in the same order. Only the
    /// sandboxed (App Store) build makes them; it needs them to hand the files back.
    public var fileBookmarks: [Data]?

    public init(id: UUID = UUID(), text: String, date: Date, appBundleID: String? = nil, pinned: Bool = false,
                image: ClipImage? = nil, files: [String]? = nil, fileBookmarks: [Data]? = nil) {
        self.id = id
        self.text = text
        self.date = date
        self.appBundleID = appBundleID
        self.pinned = pinned
        self.image = image
        self.files = files
        self.fileBookmarks = fileBookmarks
    }

    public var isImage: Bool { image != nil }
    public var isFiles: Bool { !(files ?? []).isEmpty }
}

/// Saved copies, newest first, de-duplicated. `limit` caps unpinned entries;
/// pinned entries are kept until unpinned or removed.
public struct ClipboardHistory: Equatable, Sendable {
    public private(set) var entries: [ClipEntry]
    public let limit: Int

    public init(entries: [ClipEntry] = [], limit: Int = 25) {
        self.limit = max(1, limit)
        self.entries = entries
        trim()
    }

    /// Converts the plain-text history saved by earlier versions.
    public init(legacyItems: [String], limit: Int, now: Date = Date()) {
        let entries = legacyItems
            .filter { !Self.isBlank($0) }
            .map { ClipEntry(text: $0, date: now) }
        self.init(entries: entries, limit: limit)
    }

    public var pinned: [ClipEntry] { entries.filter(\.pinned) }
    public var recent: [ClipEntry] { entries.filter { !$0.pinned } }

    /// Adds `text` at the top. Blank text is ignored; an existing copy moves to
    /// the top (keeping its pin). Returns true if the history changed.
    @discardableResult
    public mutating func add(_ text: String, app: String? = nil, date: Date = Date()) -> Bool {
        guard !Self.isBlank(text) else { return false }
        return insert(ClipEntry(text: text, date: date, appBundleID: app)) {
            $0.image == nil && $0.files == nil && $0.text == text
        }
    }

    /// Adds copied files (absolute paths) at the top. The same files, in the same
    /// order, move to the top (keeping their pin). An empty list is ignored.
    @discardableResult
    public mutating func addFiles(_ paths: [String], bookmarks: [Data]? = nil, app: String? = nil,
                                  date: Date = Date()) -> Bool {
        guard !paths.isEmpty else { return false }
        let names = paths.map { ($0 as NSString).lastPathComponent }.joined(separator: "\n")
        if let bookmarks, entries.first?.files == paths {
            // Already on top: just refresh its access.
            guard entries[0].fileBookmarks != bookmarks else { return false }
            entries[0].fileBookmarks = bookmarks
            return true
        }
        let keep = bookmarks ?? entries.first { $0.files == paths }?.fileBookmarks
        return insert(ClipEntry(text: names, date: date, appBundleID: app, files: paths, fileBookmarks: keep)) {
            $0.files == paths
        }
    }

    /// Adds an image at the top. The same image copied again moves to the top
    /// (keeping its pin). Returns true if the history changed.
    @discardableResult
    public mutating func add(image: ClipImage, app: String? = nil, date: Date = Date()) -> Bool {
        insert(ClipEntry(text: "", date: date, appBundleID: app, image: image)) { $0.image?.hash == image.hash }
    }

    /// Puts `new` on top, replacing an existing entry that `isSame` matches.
    private mutating func insert(_ new: ClipEntry, isSame: (ClipEntry) -> Bool) -> Bool {
        if let first = entries.first, isSame(first) { return false }
        var entry = new
        let app = new.appBundleID
        if let i = entries.firstIndex(where: isSame) {
            entry.id = entries[i].id
            entry.pinned = entries[i].pinned
            entry.appBundleID = app ?? entries[i].appBundleID
            entries.remove(at: i)
        }
        entries.insert(entry, at: 0)
        trim()
        return true
    }

    public mutating func remove(id: UUID) {
        entries.removeAll { $0.id == id }
    }

    public mutating func togglePin(id: UUID) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].pinned.toggle()
        trim()
    }

    /// Removes everything except pinned entries.
    public mutating func clearUnpinned() {
        entries.removeAll { !$0.pinned }
    }

    /// Auto-delete: removes unpinned entries copied before `cutoff`.
    /// Returns true if anything was removed.
    @discardableResult
    public mutating func removeUnpinned(olderThan cutoff: Date) -> Bool {
        let before = entries.count
        entries.removeAll { !$0.pinned && $0.date < cutoff }
        return entries.count != before
    }

    /// Hashes of every image the history still refers to. Saved image files
    /// not in this set can be deleted.
    public var imageHashes: Set<String> { Set(entries.compactMap(\.image?.hash)) }

    /// Entries whose text (or, for files, path) contains `query`, ignoring case. A blank query matches all.
    /// Images match words like "image" or "img", so typing that lists them.
    public func search(_ query: String) -> [ClipEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return entries }
        return entries.filter { entry in
            if entry.image != nil {
                return Self.imageWords.contains { $0.hasPrefix(q.lowercased()) }
            }
            return entry.text.localizedCaseInsensitiveContains(q)
                || (entry.files ?? []).contains { $0.localizedCaseInsensitiveContains(q) }
        }
    }

    private static let imageWords = ["image", "img", "picture", "photo", "screenshot"]

    private mutating func trim() {
        var unpinnedSeen = 0
        entries = entries.filter { entry in
            if entry.pinned { return true }
            unpinnedSeen += 1
            return unpinnedSeen <= limit
        }
    }

    private static func isBlank(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// One-line label: whitespace collapsed, truncated with an ellipsis.
    public static func menuTitle(for text: String, maxLength: Int = 50) -> String {
        let collapsed = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard collapsed.count > maxLength else { return collapsed }
        return String(collapsed.prefix(maxLength - 1)) + "…"
    }

    /// Hover preview. Long text is cut short so the tooltip
    /// stays a few lines tall and doesn't run off the screen.
    public static func tooltip(for text: String, maxLength: Int = 280) -> String {
        guard text.count > maxLength else { return text }
        let count = text.count.formatted(.number.locale(Locale(identifier: "en_US")))
        return String(text.prefix(maxLength - 1)) + "…\n(\(count) characters)"
    }

    /// One-line label for a file copy: "report.pdf", or "report.pdf and 2 more".
    public static func filesTitle(for paths: [String]) -> String {
        guard let first = paths.first else { return "" }
        let name = (first as NSString).lastPathComponent
        return paths.count == 1 ? name : "\(name) and \(paths.count - 1) more"
    }

    /// Hover preview for a file copy: one path per line, at most `maxLines`.
    public static func filesTooltip(for paths: [String], maxLines: Int = 10) -> String {
        let shown = paths.prefix(maxLines).map { ($0 as NSString).abbreviatingWithTildeInPath }
        let rest = paths.count - shown.count
        return (shown + (rest > 0 ? ["and \(rest) more"] : [])).joined(separator: "\n")
    }
}
