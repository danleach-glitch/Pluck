import CryptoKit
import Foundation
import Testing
@testable import PluckCore

@Suite struct SyncModelTests {
    private let crypto = SyncCrypto(masterKey: SymmetricKey(size: .bits256))
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000_000)

    @Test func sameContentSameNameAcrossDevices() {
        let key = SymmetricKey(size: .bits256)
        let mac = SyncCrypto(masterKey: key), phone = SyncCrypto(masterKey: key)
        let a = ClipEntry(text: "hello", date: t0), b = ClipEntry(text: "hello", date: t0.addingTimeInterval(5))
        #expect(mac.recordName(for: a) == phone.recordName(for: b))
        #expect(mac.fingerprint == phone.fingerprint)
        #expect(mac.recordName(for: a) != mac.recordName(for: ClipEntry(text: "hello!", date: t0)))
        // Another key, other names: the name says nothing about the text.
        #expect(crypto.recordName(for: a) != mac.recordName(for: a))
        #expect(crypto.fingerprint != mac.fingerprint)
    }

    @Test func textAndImageNamesDontCollide() {
        let image = ClipEntry(text: "", date: t0, image: ClipImage(hash: "abc", width: 1, height: 1, byteCount: 1))
        #expect(crypto.recordName(for: image) != crypto.recordName(for: ClipEntry(text: "abc", date: t0)))
        #expect(crypto.recordName(for: image) != crypto.recordName(for: ClipEntry(text: "image:abc", date: t0)))
    }

    @Test func payloadRoundTripsAndIsBoundToItsRecord() throws {
        let entry = ClipEntry(text: "secret", date: t0, appBundleID: "com.apple.Safari", pinned: true)
        let payload = SyncPayload(entry: entry, changed: t0)
        let sealed = try crypto.sealPayload(payload, recordName: "clip-1")
        #expect(!String(decoding: sealed, as: UTF8.self).contains("secret"))
        #expect(try crypto.openPayload(sealed, recordName: "clip-1") == payload)
        #expect(throws: (any Error).self) { try crypto.openPayload(sealed, recordName: "clip-2") }
        let other = SyncCrypto(masterKey: SymmetricKey(size: .bits256))
        #expect(throws: (any Error).self) { try other.openPayload(sealed, recordName: "clip-1") }
    }

    @Test func ledgerSendsNewChangedAndDeleted() {
        var ledger = SyncLedger()
        var h = ClipboardHistory()
        h.add("a", date: t0); h.add("b", date: t0.addingTimeInterval(1))
        let first = ledger.changes(in: h.entries, crypto: crypto)
        #expect(first.save.count == 2 && first.delete.isEmpty)
        #expect(ledger.changes(in: h.entries, crypto: crypto).save.isEmpty)

        h.togglePin(id: h.entries[1].id)
        let pinned = ledger.changes(in: h.entries, crypto: crypto)
        #expect(pinned.save == [crypto.recordName(for: h.entries[1])])

        let gone = crypto.recordName(for: h.entries[0])
        h.remove(id: h.entries[0].id)
        let removed = ledger.changes(in: h.entries, crypto: crypto)
        #expect(removed.save.isEmpty && removed.delete == [gone])
    }

    @Test func receivedEntriesArentSentBack() {
        var ledger = SyncLedger()
        var h = ClipboardHistory()
        let remote = ClipEntry(text: "from phone", date: t0, pinned: true)
        h.applyReceived(remote)
        ledger.noteReceived(remote, recordName: crypto.recordName(for: remote), changed: t0)
        let c = ledger.changes(in: h.entries, crypto: crypto)
        #expect(c.save.isEmpty && c.delete.isEmpty)
    }

    @Test func applyReceivedMergesByContentAndKeepsLocalID() {
        var h = ClipboardHistory()
        h.add("old", date: t0); h.add("x", date: t0.addingTimeInterval(10))
        let localID = h.entries[1].id
        let changed = h.applyReceived(ClipEntry(text: "old", date: t0.addingTimeInterval(20), pinned: true))
        #expect(changed)
        #expect(h.entries.map(\.text) == ["old", "x"])
        #expect(h.entries[0].id == localID && h.entries[0].pinned)
        let again = h.applyReceived(ClipEntry(text: "old", date: t0.addingTimeInterval(20), pinned: true))
        #expect(!again)
    }

    @Test func applyReceivedInsertsInDateOrderAndTrims() {
        var h = ClipboardHistory(limit: 2)
        h.add("a", date: t0); h.add("c", date: t0.addingTimeInterval(20))
        h.applyReceived(ClipEntry(text: "b", date: t0.addingTimeInterval(10)))
        #expect(h.entries.map(\.text) == ["c", "b"])
        h.applyReceived(ClipEntry(text: "too old", date: t0.addingTimeInterval(-50)))
        #expect(h.entries.map(\.text) == ["c", "b"])
    }

    @Test func removeReceived() {
        var h = ClipboardHistory()
        h.add("a", date: t0); h.add("b", date: t0)
        let name = crypto.recordName(for: h.entries[1])
        let removed = h.removeReceived { crypto.recordName(for: $0) == name }
        #expect(removed)
        #expect(h.entries.map(\.text) == ["b"])
        let again = h.removeReceived { crypto.recordName(for: $0) == name }
        #expect(!again)
    }

    @Test func fileCopiesStayOnTheMac() {
        var ledger = SyncLedger()
        var h = ClipboardHistory()
        h.add("text", date: t0)
        h.addFiles(["/Users/me/report.pdf"], bookmarks: [Data([1, 2])], date: t0.addingTimeInterval(1))
        let c = ledger.changes(in: h.entries, crypto: crypto)
        #expect(c.save == [crypto.recordName(for: h.entries[1])])
        #expect(crypto.recordName(for: h.entries[0]) != crypto.recordName(for: ClipEntry(text: "report.pdf", date: t0)))
        let received = ClipEntry(text: "report.pdf", date: t0, files: ["/Users/other/report.pdf"])
        let applied = h.applyReceived(received)
        #expect(!applied)
        #expect(h.entries.count == 2)
    }
}

@Suite struct SyncKeyPlanTests {
    @Test func accountKey() {
        #expect(SyncKeyPlan.decide(accountKey: "a", legacyKey: nil, remote: "a") == .useAccountKey)
        #expect(SyncKeyPlan.decide(accountKey: "a", legacyKey: "a", remote: "a") == .useAccountKey)
        #expect(SyncKeyPlan.decide(accountKey: "a", legacyKey: nil, remote: nil) == .claimAccountKey)
        #expect(SyncKeyPlan.decide(accountKey: "a", legacyKey: nil, remote: "b") == .mismatch)
    }

    @Test func legacyKeyMovesOverOnlyWhenItMatchesICloud() {
        #expect(SyncKeyPlan.decide(accountKey: nil, legacyKey: "a", remote: "a") == .adoptLegacyKey)
        #expect(SyncKeyPlan.decide(accountKey: nil, legacyKey: "a", remote: "b") == .waitForKey)
    }

    @Test func newAppleAccountNeverReusesAnotherAccountsKey() {
        // Switched to an account with no Pluck data: the old key isn't reused.
        #expect(SyncKeyPlan.decide(accountKey: nil, legacyKey: "old", remote: nil) == .createKey)
        #expect(SyncKeyPlan.decide(accountKey: nil, legacyKey: nil, remote: nil) == .createKey)
    }

    @Test func waitsForAKeyMadeElsewhere() {
        #expect(SyncKeyPlan.decide(accountKey: nil, legacyKey: nil, remote: "a") == .waitForKey)
    }
}

@Suite struct ClipDisplayTests {
    private func entry(_ text: String) -> ClipEntry { ClipEntry(text: text, date: Date()) }

    @Test func linksSplitIntoHostAndRest() {
        #expect(entry("https://www.expo.dev/accounts/dan?x=1").linkParts == LinkParts(host: "expo.dev", rest: "/accounts/dan?x=1"))
        #expect(entry("https://getpluck.app/").linkParts == LinkParts(host: "getpluck.app", rest: ""))
        #expect(entry("  http://a.com/b \n").kind == .link)
    }

    @Test func otherTextIsText() {
        #expect(entry("getpluck.app").kind == .text)
        #expect(entry("see https://a.com").kind == .text)
        #expect(entry("ftp://a.com/x").kind == .text)
        #expect(entry("mailto:a@b.com").kind == .text)
    }
}
