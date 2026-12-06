import Testing
@testable import PluckCore

@Suite struct ClipboardHistoryTests {
    @Test func newestFirst() {
        var h = ClipboardHistory()
        h.add("a"); h.add("b")
        #expect(h.items == ["b", "a"])
    }

    @Test func ignoresBlank() {
        var h = ClipboardHistory()
        #expect(h.add("   \n") == false)
        #expect(h.items.isEmpty)
    }

    @Test func duplicateMovesToTop() {
        var h = ClipboardHistory()
        h.add("a"); h.add("b"); h.add("a")
        #expect(h.items == ["a", "b"])
        #expect(h.add("a") == false)
    }

    @Test func respectsLimit() {
        var h = ClipboardHistory(limit: 3)
        for s in ["1", "2", "3", "4"] { h.add(s) }
        #expect(h.items == ["4", "3", "2"])
    }

    @Test func removeAndClear() {
        var h = ClipboardHistory(items: ["a", "b", "c"])
        h.remove(at: 1)
        h.remove(at: 9)
        #expect(h.items == ["a", "c"])
        h.clear()
        #expect(h.items.isEmpty)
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
