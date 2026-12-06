import Foundation

/// Access to copied files, so Pluck can put them back on the clipboard later.
///
/// macOS drops a file from the clipboard at paste time if the app that put it
/// there can't reach it, and Finder then pastes only the file's name. Desktop,
/// Documents, Downloads, iCloud Drive and other volumes are protected, so Pluck
/// needs the user's permission for them. It never reads the files' contents.
enum FileAccess {
    static let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil

    /// Called when files are copied. Outside the sandbox (the GitHub build), it
    /// opens each file without reading it, so macOS asks once per protected
    /// folder: "Pluck would like to access files in your Downloads folder".
    /// The prompt waits for an answer, so this runs off the main thread.
    ///
    /// In the sandbox (the App Store build) there's no prompt. Reading the files
    /// off the clipboard grants access for now, and the returned bookmarks keep
    /// it for later. Nil if any bookmark can't be made.
    /// `denied` gets the paths macOS refused (the user clicked Don't Allow, now
    /// or before), on the main thread.
    static func request(_ urls: [URL], denied: @escaping @MainActor ([String]) -> Void) -> [Data]? {
        guard isSandboxed else {
            let paths = urls.map(\.path)
            DispatchQueue.global(qos: .utility).async {
                let refused = paths.filter(isDenied)
                if !refused.isEmpty { DispatchQueue.main.async { MainActor.assumeIsolated { denied(refused) } } }
            }
            return nil
        }
        let bookmarks = urls.compactMap { try? $0.bookmarkData(options: .withSecurityScope) }
        return bookmarks.count == urls.count ? bookmarks : nil
    }

    /// Opens the file without reading it. True if macOS refused access. Asks the
    /// user the first time for a protected folder, and waits for the answer, so
    /// never call it on the main thread for a folder that hasn't been asked about.
    nonisolated static func isDenied(_ path: String) -> Bool {
        let fd = open(path, O_RDONLY | O_NONBLOCK)
        if fd >= 0 { close(fd); return false }
        return errno == EPERM || errno == EACCES
    }

    /// System Settings → Privacy & Security → Files & Folders.
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!

    /// Sandbox only: turns on access from saved bookmarks before the files go
    /// back on the clipboard. Access stays on until `end` is called, because
    /// macOS checks it when the user pastes, not when Pluck writes.
    static func begin(_ bookmarks: [Data]?) -> [URL] {
        guard isSandboxed, let bookmarks else { return [] }
        return bookmarks.compactMap { data in
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                     bookmarkDataIsStale: &stale),
                  url.startAccessingSecurityScopedResource() else { return nil }
            return url
        }
    }

    static func end(_ urls: [URL]) {
        urls.forEach { $0.stopAccessingSecurityScopedResource() }
    }
}
