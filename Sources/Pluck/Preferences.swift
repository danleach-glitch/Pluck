import Foundation
import PluckCore

/// UserDefaults keys and their defaults, shared by the app delegate and the Settings window.
enum Pref {
    static let enabled = "enabled"
    /// Saved copies as JSON ([ClipEntry]).
    static let entries = "entries"
    /// Plain-text history from earlier builds; migrated to `entries` on launch.
    static let legacyHistory = "history"
    static let autoCopy = "autoCopyEnabled"
    static let fallback = "copyFallbackEnabled"
    /// Save files copied in Finder (and ask macOS for access to them).
    static let saveFiles = "saveFilesEnabled"
    static let historyLimit = "historyLimit"
    static let excludedApps = "excludedApps"
    /// Delete unpinned copies older than this many hours; 0 = never.
    static let autoDeleteHours = "autoDeleteHours"
    static let autoDeleteChoices: [(hours: Int, label: String)] = [
        (0, "Never"), (1, "After 1 hour"), (24, "After 1 day"), (168, "After 7 days"), (720, "After 30 days"),
    ]

    /// Sync history with the user's other devices through iCloud. Off until they turn it on.
    static let syncEnabled = "syncEnabled"

    static let historyLimitChoices = [10, 25, 50, 100]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            enabled: true, autoCopy: true, fallback: true, saveFiles: true, historyLimit: 25, autoDeleteHours: 0,
            excludedApps: AppExclusions.defaultBundleIDs,
            syncEnabled: false,
        ])
    }
}
