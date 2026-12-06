import Foundation
import PluckCore

/// UserDefaults keys and their defaults, shared by the app delegate and the Settings window.
enum Pref {
    static let history = "history"
    static let autoCopy = "autoCopyEnabled"
    static let fallback = "copyFallbackEnabled"
    static let historyLimit = "historyLimit"
    static let excludedApps = "excludedApps"

    static let historyLimitChoices = [10, 25, 50, 100]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            autoCopy: true, fallback: true, historyLimit: 25,
            excludedApps: AppExclusions.defaultBundleIDs,
        ])
    }
}
