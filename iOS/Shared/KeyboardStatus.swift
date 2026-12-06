import Foundation

/// Whether the Pluck keyboard has been opened with Full Access. The keyboard
/// can only write to the app group once Full Access is on, so the mark itself
/// is the proof; onboarding reads it to say "the keyboard is ready".
enum KeyboardStatus {
    private static let key = "keyboardFullAccessSeen"

    private static var defaults: UserDefaults? {
        (Bundle.main.infoDictionary?["PluckAppGroup"] as? String).flatMap { UserDefaults(suiteName: $0) }
    }

    static var hasFullAccess: Bool { defaults?.bool(forKey: key) ?? false }

    static func note(fullAccess: Bool) {
        guard fullAccess, !hasFullAccess else { return }
        defaults?.set(true, forKey: key)
    }
}
