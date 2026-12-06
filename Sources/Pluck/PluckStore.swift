import AppKit
import Combine
import PluckCore

/// App state the history panel and Settings share: saved copies, on/off,
/// exclusions, and which app the user is working in.
@MainActor
final class PluckStore: ObservableObject {
    @Published private(set) var history: ClipboardHistory
    @Published private(set) var enabled: Bool
    @Published private(set) var exclusions: AppExclusions
    @Published private(set) var accessibilityAllowed = AXIsProcessTrusted()
    /// The last app other than Pluck that was frontmost: where copies come from
    /// and what "Disable in…" refers to.
    @Published private(set) var targetApp: NSRunningApplication?

    /// Called after Pluck itself writes to the clipboard, so that write isn't recorded twice.
    var afterPasteboardWrite: () -> Void = {}

    private let defaults = UserDefaults.standard
    private var observers: [NSObjectProtocol] = []
    private var timer: Timer?

    init() {
        let limit = defaults.integer(forKey: Pref.historyLimit)
        if let data = defaults.data(forKey: Pref.entries),
           let entries = try? JSONDecoder().decode([ClipEntry].self, from: data) {
            history = ClipboardHistory(entries: entries, limit: limit)
        } else {
            history = ClipboardHistory(legacyItems: defaults.stringArray(forKey: Pref.legacyHistory) ?? [], limit: limit)
        }
        enabled = defaults.bool(forKey: Pref.enabled)
        exclusions = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        targetApp = Self.externalFrontmostApp()
        save()
        defaults.removeObject(forKey: Pref.legacyHistory)

        observers.append(NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reloadSettings() }
            })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    if let app, Self.isUserApp(app) { self?.targetApp = app }
                }
            })
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let allowed = AXIsProcessTrusted()
                if allowed != self.accessibilityAllowed { self.accessibilityAllowed = allowed }
            }
        }
    }

    // MARK: History

    /// Saves a new clipboard text, unless it came from an excluded app.
    func record(_ text: String) {
        let source = Self.externalFrontmostApp()?.bundleIdentifier ?? targetApp?.bundleIdentifier
        guard !exclusions.isExcluded(source) else { return }
        guard history.add(text, app: source) else { return }
        save()
    }

    /// Puts an entry back on the clipboard and moves it to the top.
    func copy(_ entry: ClipEntry) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(entry.text, forType: .string)
        afterPasteboardWrite()
        history.add(entry.text, app: entry.appBundleID)
        save()
    }

    func remove(_ entry: ClipEntry) {
        history.remove(id: entry.id)
        save()
    }

    func togglePin(_ entry: ClipEntry) {
        history.togglePin(id: entry.id)
        save()
    }

    func clearUnpinned() {
        history.clearUnpinned()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(history.entries) {
            defaults.set(data, forKey: Pref.entries)
        }
    }

    // MARK: Settings

    func setEnabled(_ on: Bool) { defaults.set(on, forKey: Pref.enabled) }

    func toggleExclusion(_ bundleID: String) {
        var updated = exclusions
        updated.toggle(bundleID)
        defaults.set(updated.bundleIDs, forKey: Pref.excludedApps)
    }

    private func reloadSettings() {
        let on = defaults.bool(forKey: Pref.enabled)
        if on != enabled { enabled = on }
        let ex = AppExclusions(bundleIDs: defaults.stringArray(forKey: Pref.excludedApps) ?? [])
        if ex != exclusions { exclusions = ex }
        let limit = defaults.integer(forKey: Pref.historyLimit)
        if limit != history.limit {
            history = ClipboardHistory(entries: history.entries, limit: limit)
            save()
        }
    }

    private static func externalFrontmostApp() -> NSRunningApplication? {
        NSWorkspace.shared.frontmostApplication.flatMap { isUserApp($0) ? $0 : nil }
    }

    /// A regular app with a Dock icon, other than Pluck (skips loginwindow and the like).
    private static func isUserApp(_ app: NSRunningApplication) -> Bool {
        app.activationPolicy == .regular && app.bundleIdentifier != nil
            && app.bundleIdentifier != Bundle.main.bundleIdentifier
    }
}
