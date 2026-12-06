import Foundation
import Testing
@testable import PluckCore

@Suite struct ClipboardHistoryTests {
    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    @Test func newestFirst() {
        var h = ClipboardHistory()
        h.add("a"); h.add("b")
        #expect(h.entries.map(\.text) == ["b", "a"])
    }

    @Test func recordsAppAndDate() {
        var h = ClipboardHistory()
        h.add("a", app: "com.apple.Safari", date: t0)
        #expect(h.entries.first?.appBundleID == "com.apple.Safari")
        #expect(h.entries.first?.date == t0)
    }

    @Test func ignoresBlank() {
        var h = ClipboardHistory()
        #expect(h.add("   \n") == false)
        #expect(h.entries.isEmpty)
    }

    @Test func duplicateMovesToTopWithNewDateAndApp() {
        var h = ClipboardHistory()
        h.add("a", app: "x", date: t0); h.add("b")
        h.add("a", app: "y", date: t0.addingTimeInterval(60))
        #expect(h.entries.map(\.text) == ["a", "b"])
        #expect(h.entries[0].appBundleID == "y")
        #expect(h.entries[0].date == t0.addingTimeInterval(60))
        #expect(h.add("a") == false)
    }

    @Test func duplicateKeepsPin() {
        var h = ClipboardHistory()
        h.add("a"); h.add("b")
        h.togglePin(id: h.entries[1].id) // pin "a"
        h.add("a")
        #expect(h.entries[0].text == "a")
        #expect(h.entries[0].pinned)
    }

    @Test func limitAppliesOnlyToUnpinned() {
        var h = ClipboardHistory(limit: 2)
        h.add("1")
        h.togglePin(id: h.entries[0].id)
        for s in ["2", "3", "4"] { h.add(s) }
        #expect(h.recent.map(\.text) == ["4", "3"])
        #expect(h.pinned.map(\.text) == ["1"])
    }

    @Test func removeAndClearKeepsPinned() {
        var h = ClipboardHistory()
        for s in ["a", "b", "c"] { h.add(s) }      // c b a
        h.remove(id: h.entries[1].id)               // drop b
        #expect(h.entries.map(\.text) == ["c", "a"])
        h.togglePin(id: h.entries[1].id)            // pin a
        h.clearUnpinned()
        #expect(h.entries.map(\.text) == ["a"])
    }

    @Test func searchIsCaseInsensitive() {
        var h = ClipboardHistory()
        for s in ["Hello World", "goodbye", "WORLDWIDE"] { h.add(s) }
        #expect(h.search("world").map(\.text) == ["WORLDWIDE", "Hello World"])
        #expect(h.search("  ").count == 3)
    }

    @Test func migratesLegacyStrings() {
        let h = ClipboardHistory(legacyItems: ["new", "old", ""], limit: 25, now: t0)
        #expect(h.entries.map(\.text) == ["new", "old"])
        #expect(h.entries.allSatisfy { $0.date == t0 && $0.appBundleID == nil && !$0.pinned })
    }

    @Test func roundTripsThroughJSON() throws {
        var h = ClipboardHistory()
        h.add("a", app: "x", date: t0)
        h.togglePin(id: h.entries[0].id)
        let data = try JSONEncoder().encode(h.entries)
        let back = ClipboardHistory(entries: try JSONDecoder().decode([ClipEntry].self, from: data))
        #expect(back.entries == h.entries)
    }

    @Test func menuTitleCollapsesAndTruncates() {
        #expect(ClipboardHistory.menuTitle(for: "  hello\n\n  world ") == "hello world")
        let long = String(repeating: "x", count: 80)
        let title = ClipboardHistory.menuTitle(for: long, maxLength: 10)
        #expect(title.count == 10)
        #expect(title.hasSuffix("…"))
    }

    @Test func tooltipKeepsShortTextWhole() {
        #expect(ClipboardHistory.tooltip(for: "short text") == "short text")
    }

    @Test func tooltipTruncatesLongTextAndShowsLength() {
        let long = String(repeating: "word ", count: 200) // 1,000 characters
        let tip = ClipboardHistory.tooltip(for: long, maxLength: 100)
        #expect(tip.hasPrefix(String(long.prefix(99))))
        #expect(tip.contains("…"))
        #expect(tip.hasSuffix("(1,000 characters)"))
        #expect(tip.count < 130)
    }
}

@Suite struct ClipboardHistoryExpiryTests {
    @Test func removesOnlyOldUnpinned() {
        let now = Date(timeIntervalSince1970: 100_000)
        var h = ClipboardHistory(entries: [
            ClipEntry(text: "new", date: now.addingTimeInterval(-60)),
            ClipEntry(text: "old pinned", date: now.addingTimeInterval(-90_000), pinned: true),
            ClipEntry(text: "old", date: now.addingTimeInterval(-90_000)),
        ])
        let cutoff = now.addingTimeInterval(-86_400)
        let first = h.removeUnpinned(olderThan: cutoff)
        #expect(first)
        #expect(h.entries.map(\.text) == ["new", "old pinned"])
        let second = h.removeUnpinned(olderThan: cutoff)
        #expect(!second)
    }
}
