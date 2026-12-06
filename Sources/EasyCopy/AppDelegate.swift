import AppKit
import ServiceManagement
import EasyCopyCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let watcher = SelectionWatcher()
    private let monitor = PasteboardMonitor()
    private var history = ClipboardHistory()
    private let defaults = UserDefaults.standard

    private enum Key {
        static let history = "history"
        static let autoCopy = "autoCopyEnabled"
        static let fallback = "copyFallbackEnabled"
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: [Key.autoCopy: true, Key.fallback: true])
        history = ClipboardHistory(items: defaults.stringArray(forKey: Key.history) ?? [])

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "EasyCopy")
            button.image?.isTemplate = true
        }
        menu.delegate = self
        statusItem.menu = menu

        watcher.isEnabled = defaults.bool(forKey: Key.autoCopy)
        watcher.useCopyFallback = defaults.bool(forKey: Key.fallback)
        watcher.start()

        monitor.onNewText = { [weak self] text in self?.record(text) }
        monitor.start()

        if !AXIsProcessTrusted() { requestAccessibility() }
    }

    // MARK: History

    private func record(_ text: String) {
        guard history.add(text) else { return }
        save()
    }

    private func save() { defaults.set(history.items, forKey: Key.history) }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !AXIsProcessTrusted() {
            let item = NSMenuItem(title: "⚠︎ Grant Accessibility Access…", action: #selector(requestAccessibility), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
            menu.addItem(.separator())
        }

        let header = NSMenuItem(title: "Recent Copies", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if history.items.isEmpty {
            let empty = NSMenuItem(title: "Nothing copied yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for (index, text) in history.items.enumerated() {
            let key = index < 9 ? String(index + 1) : ""
            let item = NSMenuItem(title: ClipboardHistory.menuTitle(for: text), action: #selector(copyHistoryItem(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = []
            item.target = self
            item.tag = index
            item.toolTip = String(text.prefix(500))
            if index == 0 { item.state = .on }
            menu.addItem(item)
        }

        menu.addItem(.separator())
        menu.addItem(toggle("Copy on Select", Key.autoCopy, #selector(toggleAutoCopy)))
        menu.addItem(toggle("Use ⌘C in Apps Without Accessibility", Key.fallback, #selector(toggleFallback)))
        let login = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)

        menu.addItem(.separator())
        let clear = NSMenuItem(title: "Clear History", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        clear.isEnabled = !history.items.isEmpty
        menu.addItem(clear)
        menu.addItem(NSMenuItem(title: "Quit EasyCopy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func toggle(_ title: String, _ key: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = defaults.bool(forKey: key) ? .on : .off
        return item
    }

    @objc private func copyHistoryItem(_ sender: NSMenuItem) {
        guard history.items.indices.contains(sender.tag) else { return }
        let text = history.items[sender.tag]
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        monitor.ignoreCurrent()
        record(text) // moves it to the top
    }

    @objc private func toggleAutoCopy() {
        let on = !defaults.bool(forKey: Key.autoCopy)
        defaults.set(on, forKey: Key.autoCopy)
        watcher.isEnabled = on
    }

    @objc private func toggleFallback() {
        let on = !defaults.bool(forKey: Key.fallback)
        defaults.set(on, forKey: Key.fallback)
        watcher.useCopyFallback = on
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("EasyCopy: login item change failed: \(error)")
        }
    }

    @objc private func clearHistory() {
        history.clear()
        save()
    }

    @objc private func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }
}
