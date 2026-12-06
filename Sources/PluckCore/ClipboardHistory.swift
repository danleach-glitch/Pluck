import Foundation

/// Most-recent-first list of copied strings, de-duplicated and capped.
public struct ClipboardHistory: Equatable, Sendable {
    public private(set) var items: [String]
    public let limit: Int

    public init(items: [String] = [], limit: Int = 25) {
        self.limit = max(1, limit)
        self.items = Array(items.prefix(self.limit))
    }

    /// Adds `text` to the top. Blank text is ignored; an existing copy moves to the top.
    /// Returns true if the history changed.
    @discardableResult
    public mutating func add(_ text: String) -> Bool {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if items.first == text { return false }
        items.removeAll { $0 == text }
        items.insert(text, at: 0)
        if items.count > limit { items.removeLast(items.count - limit) }
        return true
    }

    public mutating func remove(at index: Int) {
        guard items.indices.contains(index) else { return }
        items.remove(at: index)
    }

    public mutating func clear() { items.removeAll() }

    /// One-line label for a menu: whitespace collapsed, truncated with an ellipsis.
    public static func menuTitle(for text: String, maxLength: Int = 50) -> String {
        let collapsed = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard collapsed.count > maxLength else { return collapsed }
        return String(collapsed.prefix(maxLength - 1)) + "…"
    }

    /// Hover preview for a menu item. Long text is cut short so the tooltip
    /// stays a few lines tall and doesn't run off the screen.
    public static func tooltip(for text: String, maxLength: Int = 280) -> String {
        guard text.count > maxLength else { return text }
        let count = text.count.formatted(.number.locale(Locale(identifier: "en_US")))
        return String(text.prefix(maxLength - 1)) + "…\n(\(count) characters)"
    }
}
