import AppKit
import SwiftUI
import Combine
import PluckCore

/// What the history panel shows and which row is selected.
@MainActor
final class HistoryPanelModel: ObservableObject {
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            selectFirst()
            // While searching, show which match Return will copy.
            keyboardActive = !query.isEmpty
        }
    }
    /// The row ↑↓ and Return act on. Only drawn once `keyboardActive` is true,
    /// so it isn't mistaken for "what's on the clipboard".
    @Published var selectedID: UUID?
    @Published private(set) var keyboardActive = false
    /// What's on the clipboard now; the matching row is marked in yellow.
    @Published private(set) var clipboardText: String?
    @Published private(set) var clipboardImageHash: String?
    /// Paths of files on the clipboard now, if it holds files.
    @Published private(set) var clipboardFiles: [String]?
    /// Bumped each time the panel opens, so the view can reset scroll and focus.
    @Published private(set) var openCount = 0
    /// Bumped to ask the list to scroll to the very top.
    @Published private(set) var scrollToTopCount = 0
    /// ⌘ is held: rows show their ⌘1–9 shortcuts.
    @Published var commandHeld = false

    let store: PluckStore
    var onChoose: (ClipEntry) -> Void = { _ in }
    var onOpenSettings: () -> Void = {}
    var onOpenSyncSettings: () -> Void = {}
    var onOpenAbout: () -> Void = {}

    init(store: PluckStore) { self.store = store }

    /// The type filter under the search (nil: all).
    @Published var kind: ClipKind?
    private var found: [ClipEntry] {
        let all = store.history.search(query)
        guard let kind else { return all }
        return all.filter { $0.kind == kind }
    }
    var pinned: [ClipEntry] { found.filter(\.pinned) }
    var recent: [ClipEntry] { found.filter { !$0.pinned } }
    /// Rows in on-screen order: pinned first, then recent.
    var rows: [ClipEntry] { pinned + recent }

    func prepareForOpen() {
        query = ""
        kind = nil
        keyboardActive = false
        let pb = NSPasteboard.general
        clipboardText = pb.string(forType: .string)
        clipboardFiles = PasteboardMonitor.fileURLs(on: pb)?.map(\.path)
        store.recheckDeniedFiles()
        clipboardImageHash = store.clipboardImage.flatMap { $0.changeCount == pb.changeCount ? $0.hash : nil }
        selectFirst()
        commandHeld = false
        openCount += 1
    }

    func isOnClipboard(_ entry: ClipEntry) -> Bool {
        if let image = entry.image { return image.hash == clipboardImageHash }
        if let files = entry.files { return files == clipboardFiles }
        return clipboardFiles == nil && entry.text == clipboardText
    }

    func selectFirst() { selectedID = rows.first?.id }

    func moveSelection(_ delta: Int) {
        let rows = rows
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == selectedID } ?? -1
        // The first press just reveals the selection on the top row.
        let next = keyboardActive ? min(max(current + delta, 0), rows.count - 1) : max(current, 0)
        selectedID = rows[next].id
        keyboardActive = true
    }

    func chooseSelected() {
        guard let entry = rows.first(where: { $0.id == selectedID }) else { return }
        onChoose(entry)
    }

    /// ⌘1–⌘9 pick the nth row on screen.
    func choose(number: Int) {
        let rows = rows
        guard (1...9).contains(number), number <= rows.count else { return }
        onChoose(rows[number - 1])
    }

    /// Pins or unpins. A newly pinned copy moves to the Pinned section at the
    /// top, so the list scrolls up to show it.
    func togglePin(_ entry: ClipEntry) {
        store.togglePin(entry)
        if !entry.pinned { scrollToTopCount += 1 }
    }

    var selected: ClipEntry? { rows.first { $0.id == selectedID } }

    func remove(_ entry: ClipEntry) {
        let rows = rows
        let i = rows.firstIndex { $0.id == entry.id }
        store.remove(entry)
        if selectedID == entry.id, let i {
            let remaining = self.rows
            selectedID = remaining.isEmpty ? nil : remaining[min(i, remaining.count - 1)].id
        }
    }
}

/// A floating panel under the menu bar icon. Non-activating, so the app you were
/// in stays frontmost, but it still takes keystrokes for search and navigation.
final class HistoryPanel: NSPanel {
    init<V: View>(content: V, size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

        let host = NSHostingView(rootView: content)
        host.frame = NSRect(origin: .zero, size: size)
        host.wantsLayer = true
        host.layer?.cornerRadius = 14
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        contentView = host
    }

    override var canBecomeKey: Bool { true }
}

@MainActor
final class HistoryPanelController {
    static let size = NSSize(width: 400, height: 540)

    let model: HistoryPanelModel
    private let panel: HistoryPanel
    private weak var button: NSStatusBarButton?
    private var keyMonitor: Any?
    private var flagsMonitor: Any?
    private var clickMonitor: Any?
    private var resignObserver: NSObjectProtocol?

    var isOpen: Bool { panel.isVisible }

    init(store: PluckStore, button: NSStatusBarButton?) {
        model = HistoryPanelModel(store: store)
        panel = HistoryPanel(content: HistoryView(model: model), size: Self.size)
        self.button = button
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
    }

    func toggle() { isOpen ? close() : open() }

    func open() {
        guard let button, let buttonWindow = button.window else { return }
        model.prepareForOpen()

        // Under the icon, kept on screen.
        let iconFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let screen = buttonWindow.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        var x = iconFrame.midX - Self.size.width / 2
        x = min(max(x, visible.minX + 8), visible.maxX - Self.size.width - 8)
        let y = iconFrame.minY - 6 - Self.size.height
        panel.setFrameOrigin(NSPoint(x: x, y: y))

        panel.makeKeyAndOrderFront(nil)
        button.highlight(true)
        installMonitors()
    }

    func close() {
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        button?.highlight(false)
        removeMonitors()
    }

    private func installMonitors() {
        removeMonitors()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            return self.handleKey(event) ? nil : event
        }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            let held = event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
            if self.model.commandHeld != held { self.model.commandHeld = held }
            return event
        }
        // Clicks in other apps don't always take key from a non-activating panel.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func removeMonitors() {
        [keyMonitor, clickMonitor, flagsMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        keyMonitor = nil
        flagsMonitor = nil
        clickMonitor = nil
    }

    /// Returns true if the key was handled.
    private func handleKey(_ event: NSEvent) -> Bool {
        let cmd = event.modifierFlags.contains(.command)
        switch event.keyCode {
        case 125: model.moveSelection(1); return true            // ↓
        case 126: model.moveSelection(-1); return true           // ↑
        case 36, 76: model.chooseSelected(); return true         // Return, Enter
        case 53: close(); return true                            // Esc
        default: break
        }
        if cmd, let chars = event.charactersIgnoringModifiers {
            if let n = Int(chars), (1...9).contains(n) { model.choose(number: n); return true }
            if chars == "," { model.onOpenSettings(); return true }
            if chars == "p", let entry = model.selected { model.togglePin(entry); return true }
            if event.keyCode == 51, let entry = model.selected { model.remove(entry); return true } // ⌘⌫
            if chars == "w" { close(); return true }
        }
        return false
    }
}
