/// Apps (by bundle ID) where Pluck never copies on select.
public struct AppExclusions: Equatable, Sendable {
    public private(set) var bundleIDs: [String]

    /// Excluded on first launch: password managers, where a selection is likely a secret.
    public static let defaultBundleIDs = [
        "com.1password.1password",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
        "com.apple.Passwords",
    ]

    public init(bundleIDs: [String]) {
        self.bundleIDs = []
        bundleIDs.forEach { add($0) }
    }

    public func isExcluded(_ bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return bundleIDs.contains(bundleID)
    }

    public mutating func add(_ bundleID: String) {
        guard !bundleID.isEmpty, !bundleIDs.contains(bundleID) else { return }
        bundleIDs.append(bundleID)
    }

    public mutating func remove(_ bundleID: String) {
        bundleIDs.removeAll { $0 == bundleID }
    }

    public mutating func toggle(_ bundleID: String) {
        if isExcluded(bundleID) { remove(bundleID) } else { add(bundleID) }
    }
}
