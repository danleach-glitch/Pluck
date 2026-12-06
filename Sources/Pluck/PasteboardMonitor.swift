import AppKit

/// Polls the general pasteboard and reports new text or images.
/// Skips items apps mark as concealed or transient (e.g. password managers).
final class PasteboardMonitor {
    var onNewText: ((String) -> Void)?
    /// Raw PNG or TIFF data, not yet checked or converted.
    var onNewImage: ((Data) -> Void)?
    /// While paused, copies are seen but not reported, so they don't
    /// show up in history when Pluck is turned back on.
    var isPaused = false

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?

    private static let skippedTypes: Set<NSPasteboard.PasteboardType> = [
        .init("org.nspasteboard.ConcealedType"),
        .init("org.nspasteboard.TransientType"),
        .init("com.agilebits.onepassword"),
    ]

    init() { lastChangeCount = pasteboard.changeCount }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            self?.check()
        }
    }

    /// Call after Pluck writes to the pasteboard itself, so that write isn't re-reported.
    func ignoreCurrent() { lastChangeCount = pasteboard.changeCount }

    private func check() {
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        guard !isPaused else { return }
        let types = Set(pasteboard.types ?? [])
        guard types.isDisjoint(with: Self.skippedTypes) else { return }
        if let image = ClipboardImage.rawData(on: pasteboard) {
            onNewImage?(image)
        } else if let text = pasteboard.string(forType: .string) {
            onNewText?(text)
        }
    }
}
