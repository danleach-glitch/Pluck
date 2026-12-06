import Foundation

/// One saved copy.
public struct ClipEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var text: String
    public var date: Date
    /// The app that was frontmost when the text was copied, if known.
    public var appBundleID: String?
    public var pinned: Bool

    public init(id: UUID = UUID(), text: String, date: Date, appBundleID: String? = nil, pinned: Bool = false) {
        self.id = id
        self.text = text
        self.date = date
        self.appBundleID = appBundleID
        self.pinned = pinned
    }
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
        if entries.first?.text == text { return false }
        var entry = ClipEntry(text: text, date: date, appBundleID: app)
        if let i = entries.firstIndex(where: { $0.text == text }) {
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

    /// Entries whose text contains `query`, ignoring case. A blank query matches all.
    public func search(_ query: String) -> [ClipEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return entries }
        return entries.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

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
}
