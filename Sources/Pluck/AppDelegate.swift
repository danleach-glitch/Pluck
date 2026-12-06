import AppKit
import SwiftUI
import PluckCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let menu = NSMenu()
    private let watcher = SelectionWatcher()
    private let monitor = PasteboardMonitor()
    private var history = ClipboardHistory()
    private let defaults = UserDefaults.standard
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Pref.registerDefaults()
        history = ClipboardHistory(items: defaults.stringArray(forKey: Pref.history) ?? [],
                                   limit: defaults.integer(forKey: Pref.historyLimit))

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = MenuBarIcon.make()
        menu.delegate = self
        statusItem.menu = menu

        applySettings()
        watcher.start()
        NotificationCenter.default.addObserver(self, selector: #selector(applySettings),
                                               name: UserDefaults.didChangeNotification, object: nil)

        monitor.onNewText = { [weak self] text in self?.record(text) }
        monitor.start()

        if !AXIsProcessTrusted() { requestAccessibility() }
    }

    /// Reads the Settings values into the running app. Called on launch and whenever defaults change.
    @objc private func applySettings() {
        let on = defaults.bool(forKey: Pref.enabled)
        watcher.isEnabled = on && defaults.bool(forKey: Pref.autoCopy)
        monitor.isPaused = !on
        statusItem?.button?.appearsDisabled = !on
        watcher.useCopyFallback = defaults.bool(forKey: Pref.fallback)
        watcher.exclusions = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        let limit = defaults.integer(forKey: Pref.historyLimit)
        if limit != history.limit {
            history = ClipboardHistory(items: history.items, limit: limit)
            save()
        }
    }

    // MARK: History

    private func record(_ text: String) {
        guard history.add(text) else { return }
        save()
    }

    private func save() { defaults.set(history.items, forKey: Pref.history) }

    private func clearHistory() {
        history.clear()
        save()
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if !defaults.bool(forKey: Pref.enabled) {
            let off = NSMenuItem(title: "Pluck is off", action: nil, keyEquivalent: "")
            off.isEnabled = false
            menu.addItem(off)
            menu.addItem(item("Turn Pluck On", #selector(toggleEnabled)))
            menu.addItem(.separator())
        } else if !AXIsProcessTrusted() {
            menu.addItem(item("⚠︎ Grant Accessibility Access…", #selector(requestAccessibility)))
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
            let entry = item(ClipboardHistory.menuTitle(for: text), #selector(copyHistoryItem(_:)), key: key)
            entry.keyEquivalentModifierMask = []
            entry.tag = index
            entry.toolTip = ClipboardHistory.tooltip(for: text)
            if index == 0 {
                entry.state = .on
                entry.onStateImage = MenuBarIcon.currentDot
            }
            menu.addItem(entry)
        }

        menu.addItem(.separator())
        if defaults.bool(forKey: Pref.enabled) {
            menu.addItem(disableMenuItem())
        }
        let clear = item("Clear History", #selector(clearHistoryFromMenu))
        clear.isEnabled = !history.items.isEmpty
        menu.addItem(clear)

        menu.addItem(.separator())
        menu.addItem(item("About Pluck", #selector(showAbout)))
        menu.addItem(item("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Pluck", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// "Disable Pluck ▸" with Everywhere (turns Pluck off) and In <app you were using>.
    private func disableMenuItem() -> NSMenuItem {
        let parent = NSMenuItem(title: "Disable Pluck", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.addItem(item("Everywhere", #selector(toggleEnabled)))
        if let app = NSWorkspace.shared.frontmostApplication,
           let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier {
            let inApp = item("In \(app.localizedName ?? id)", #selector(toggleExclusion(_:)))
            inApp.representedObject = id
            inApp.state = watcher.exclusions.isExcluded(id) ? .on : .off
            if let url = app.bundleURL {
                let icon = NSWorkspace.shared.icon(forFile: url.path)
                icon.size = NSSize(width: 16, height: 16)
                inApp.image = icon
            }
            sub.addItem(inApp)
        }
        parent.submenu = sub
        return parent
    }

    @objc private func toggleEnabled() {
        defaults.set(!defaults.bool(forKey: Pref.enabled), forKey: Pref.enabled) // applySettings picks it up
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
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

    @objc private func clearHistoryFromMenu() { clearHistory() }

    @objc private func toggleExclusion(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        var exclusions = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        exclusions.toggle(id)
        defaults.set(exclusions.bundleIDs, forKey: Pref.excludedApps) // applySettings picks it up
    }

    @objc private func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    // MARK: Windows

    @objc private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(clearHistory: { [weak self] in self?.clearHistory() })
            let w = makeWindow(view, title: "Pluck Settings", style: [.titled, .closable, .fullSizeContentView])
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            settingsWindow = w
        }
        bringForward(settingsWindow)
    }

    @objc private func showAbout() {
        if aboutWindow == nil {
            let view = AboutView(close: { [weak self] in self?.aboutWindow?.orderOut(nil) })
            let w = BorderlessCardWindow(content: view, size: NSSize(width: 340, height: 380))
            w.title = "About Pluck"
            // Clicking anywhere else dismisses it, like a popover.
            NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { _ in
                w.orderOut(nil)
            }
            aboutWindow = w
        }
        bringForward(aboutWindow)
    }

    private func makeWindow<V: View>(_ view: V, title: String, style: NSWindow.StyleMask) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: view))
        w.title = title
        w.styleMask = style
        w.isReleasedWhenClosed = false
        w.center()
        return w
    }

    /// A menu bar app has to activate itself, or its window opens behind the frontmost app.
    private func bringForward(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
