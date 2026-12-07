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
        #if DEBUG
        // -PluckRenderPanel <path> [dark|light] [-cmd] [-select]: draw the panel to a PNG and quit.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-PluckRenderPanel"), i + 1 < args.count {
            let dark = args.count > i + 2 && args[i + 2] == "dark"
            // Demo copies (never saved), drawn in a plain stack: ImageRenderer skips lazy stacks.
            let now = Date()
            let demo: [ClipEntry] = [
                ("Wi-Fi: Larchwood-Guest · password on the fridge", "com.apple.Notes", 1500, true),
                ("the north trail closes at 4 pm", "com.apple.Safari", 0.1, false),
                ("git switch -c fix/menu-spacing", "com.apple.Terminal", 9, false),
                ("Thanks! I'll send the slides over before Friday.", "com.apple.mail", 22, false),
                ("https://www.nps.gov/yose/planyourvisit/conditions.htm", "com.apple.Safari", 41, false),
                ("Gate B32, boarding 18:40", "com.apple.MobileSMS", 60, false),
                ("Table for four, 7:30, under Rivera", "com.apple.Notes", 95, false),
            ].map { ClipEntry(text: $0.0, date: now.addingTimeInterval(Double(-$0.2 * 60)), appBundleID: $0.1, pinned: $0.3) }
            let selectedIndex = args.contains("-select") ? 2 : -1
            let rows = VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(demo.enumerated()), id: \.element.id) { n, entry in
                    ClipRow(entry: entry, store: self.store, number: n + 1, selected: n == selectedIndex,
                            onClipboard: entry.text.hasPrefix("the north trail"), showNumber: args.contains("-cmd"),
                            onChoose: {}, onPin: {}, onRemove: {})
                }
            }
            let panelish = VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    PaperWordmark(size: 17); Spacer()
                    Text("Synced").font(.system(size: 12)).foregroundStyle(.secondary)
                    Image(systemName: "gearshape").font(.system(size: 14)).foregroundStyle(.secondary)
                }
                    .padding(.horizontal, 18).padding(.top, 14)
                VStack(spacing: 0) {
                    Text("Search copies").font(.system(size: 15)).foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 7)
                    Rectangle().fill(Color.paperLine).frame(height: 1.5)
                }
                .padding(.horizontal, 18).padding(.top, 8)
                HStack(spacing: 16) {
                    PaperFilterLabel(title: "All", on: true)
                    ForEach(["Text", "Links", "Images", "Files"], id: \.self) { PaperFilterLabel(title: $0, on: false) }
                }
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 9)
                rows
            }
            .frame(width: 400).background(Color.flat)
            let screen: AnyView = args.contains("-about") ? AnyView(AboutView(close: {}))
                : args.contains("-settings") ? AnyView(SettingsView(store: store))
                : AnyView(panelish)
            let renderer = ImageRenderer(content: screen.environment(\.colorScheme, dark ? .dark : .light))
            renderer.scale = 2
            if let image = renderer.cgImage {
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: args[i + 1]))
            }
            exit(0)
        }
        #endif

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
        #if DEBUG
        // -PluckShowPanel: open the panel at launch, to check its layout.
        if ProcessInfo.processInfo.arguments.contains("-PluckShowPanel") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.panel.open() }
        }
        #endif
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
            // As tall as the General tab, so there's no empty space under it.
            let measure = NSHostingView(rootView: SettingsView(store: store, updates: updates, tab: .general))
            let size = NSSize(width: SettingsView.size.width, height: ceil(measure.fittingSize.height))
            let view = SettingsView(store: store, updates: updates,
                                    close: { [weak self] in self?.settingsWindow?.orderOut(nil) },
                                    tab: tab ?? .general, height: size.height)
            let w = BorderlessCardWindow(content: view, size: size)
            w.title = "Pluck Settings"
            settingsWindow = w
        }
        bringForward(settingsWindow)
    }

    private func showAbout() {
        if aboutWindow == nil {
            let view = AboutView(close: { [weak self] in self?.aboutWindow?.orderOut(nil) })
            let w = BorderlessCardWindow(content: view, size: NSSize(width: 340, height: 230))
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
