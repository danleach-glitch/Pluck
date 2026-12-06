import CryptoKit
import Foundation
import Testing
@testable import PluckCore

@Suite struct ImageHistoryTests {
    private let cat = ClipImage(hash: "aaa", width: 1280, height: 800, byteCount: 2_000)
    private let dog = ClipImage(hash: "bbb", width: 10, height: 10, byteCount: 100)

    @Test func addsImageOnTop() {
        var h = ClipboardHistory()
        h.add("a")
        let added = h.add(image: cat, app: "com.apple.Preview")
        #expect(added)
        #expect(h.entries.first?.image == cat)
        #expect(h.entries.first?.text == "")
        #expect(h.entries.first?.appBundleID == "com.apple.Preview")
    }

    @Test func sameImageMovesToTopKeepingPin() {
        var h = ClipboardHistory()
        h.add(image: cat); h.add("a")
        h.togglePin(id: h.entries[1].id)
        let id = h.entries[1].id
        let moved = h.add(image: cat)
        #expect(moved)
        #expect(h.entries.count == 2)
        #expect(h.entries[0].id == id)
        #expect(h.entries[0].pinned)
        let again = h.add(image: cat)
        #expect(!again)
    }

    @Test func imagesAndTextDontCollide() {
        var h = ClipboardHistory()
        h.add(image: cat); h.add(image: dog); h.add("aaa")
        #expect(h.entries.count == 3)
        #expect(h.imageHashes == ["aaa", "bbb"])
    }

    @Test func limitCountsImages() {
        var h = ClipboardHistory(limit: 2)
        h.add(image: cat); h.add("a"); h.add(image: dog)
        #expect(h.imageHashes == ["bbb"])
    }

    @Test func searchFindsImagesByWord() {
        var h = ClipboardHistory()
        h.add(image: cat); h.add("an image of text"); h.add("other")
        #expect(h.search("ima").count == 2)
        #expect(h.search("screenshot").count == 1)
        #expect(h.search("other").count == 1)
    }

    @Test func decodesEntriesSavedBeforeImages() throws {
        let json = #"[{"id":"9C1B6C1E-1D1F-4F6B-9A31-3B9F0A1A2B3C","text":"old","date":0,"pinned":false}]"#
        let entries = try JSONDecoder().decode([ClipEntry].self, from: Data(json.utf8))
        #expect(entries.first?.text == "old")
        #expect(entries.first?.image == nil)
    }

    @Test func imageEntriesRoundTripThroughVault() throws {
        var h = ClipboardHistory()
        h.add(image: cat, app: "x")
        let key = SymmetricKey(size: .bits256)
        #expect(try HistoryVault.open(HistoryVault.seal(h.entries, key: key), key: key) == h.entries)
    }

    @Test func rawDataRoundTripsAndIsEncrypted() throws {
        let key = SymmetricKey(size: .bits256)
        let plain = Data("PNG pixels here".utf8)
        let sealed = try HistoryVault.sealData(plain, key: key)
        #expect(sealed.range(of: plain) == nil)
        #expect(try HistoryVault.openData(sealed, key: key) == plain)
    }

    @Test func dimensionsLabel() {
        #expect(cat.dimensions == "1,280 × 800")
    }
}
