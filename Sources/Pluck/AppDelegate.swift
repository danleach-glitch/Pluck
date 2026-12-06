import AppKit
import SwiftUI
import PluckCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var store: PluckStore!
    private var panel: HistoryPanelController!
    private let watcher = SelectionWatcher()
    private let monitor = PasteboardMonitor()
    private let defaults = UserDefaults.standard
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?
    private var guideWindow: NSWindow?
    private var updates: Updates?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Pref.registerDefaults()
        #if Sparkle
        updates = Updates()
        #endif
        store = PluckStore()
        store.afterPasteboardWrite = { [monitor] in monitor.ignoreCurrent() }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = MenuBarIcon.make()
            button.target = self
            button.action = #selector(togglePanel)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        panel = HistoryPanelController(store: store, button: statusItem.button)
        panel.model.onChoose = { [weak self] entry in
            self?.store.copy(entry)
            self?.panel.close()
        }
        panel.model.onOpenSettings = { [weak self] in self?.panel.close(); self?.showSettings() }
        panel.model.onOpenSyncSettings = { [weak self] in self?.panel.close(); self?.showSettings(tab: .sync) }
        panel.model.onOpenAbout = { [weak self] in self?.panel.close(); self?.showAbout() }

        applySettings()
        watcher.start()
        NotificationCenter.default.addObserver(self, selector: #selector(applySettings),
                                               name: UserDefaults.didChangeNotification, object: nil)

        monitor.onNewText = { [weak self] text in self?.store.record(text) }
        monitor.onNewImage = { [weak self] data in self?.store.recordImage(data) }
        monitor.onNewFiles = { [weak self] files in self?.store.record(files: files) }
        monitor.start()

        // iCloud tells Pluck about changes from other devices with a silent push.
        if store.sync != nil { NSApp.registerForRemoteNotifications() }

        AccessibilityAccess.showGuide = { [weak self] in self?.showAccessibilityGuide() }
        if !AXIsProcessTrusted() { AccessibilityAccess.requestAtLaunch() }
    }

    /// Reads the Settings values into the watchers. Called on launch and whenever defaults change.
    @objc private func applySettings() {
        let on = defaults.bool(forKey: Pref.enabled)
        watcher.isEnabled = on && defaults.bool(forKey: Pref.autoCopy)
        watcher.useCopyFallback = defaults.bool(forKey: Pref.fallback)
        watcher.exclusions = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        monitor.isPaused = !on
        monitor.savesFiles = defaults.bool(forKey: Pref.saveFiles)
        statusItem?.button?.appearsDisabled = !on
    }

    @objc private func togglePanel() {
        store.sync?.fetchNow()
        panel.toggle()
    }


    // MARK: Windows

    private func showSettings(tab: SettingsView.Tab? = nil) {
        if let tab, settingsWindow != nil {
            NotificationCenter.default.post(name: SettingsView.showTab, object: tab)
        }
        if settingsWindow == nil {
            let view = SettingsView(store: store, updates: updates,
                                    close: { [weak self] in self?.settingsWindow?.orderOut(nil) },
                                    tab: tab ?? .general)
            let w = BorderlessCardWindow(content: view, size: SettingsView.size)
            w.title = "Pluck Settings"
            settingsWindow = w
        }
        bringForward(settingsWindow)
    }

    private func showAbout() {
        if aboutWindow == nil {
            let view = AboutView(close: { [weak self] in self?.aboutWindow?.orderOut(nil) })
            let w = BorderlessCardWindow(content: view, size: NSSize(width: 340, height: 420))
            w.title = "About Pluck"
            // Clicking anywhere else dismisses it, like a popover.
            NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: w, queue: .main) { _ in
                w.orderOut(nil)
            }
            aboutWindow = w
        }
        bringForward(aboutWindow)
    }

    private func showAccessibilityGuide() {
        if guideWindow == nil {
            let view = AccessibilityGuideView(store: store, close: { [weak self] in self?.guideWindow?.orderOut(nil) })
            let w = BorderlessCardWindow(content: view, size: AccessibilityGuideView.size)
            w.title = "Set Up Pluck"
            w.center()
            guideWindow = w
        }
        bringForward(guideWindow)
    }

    /// A menu bar app has to activate itself, or its window opens behind the frontmost app.
    private func bringForward(_ window: NSWindow?) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
