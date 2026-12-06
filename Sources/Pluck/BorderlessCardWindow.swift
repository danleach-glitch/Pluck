import AppKit
import SwiftUI

/// A window with no title bar at all: rounded corners, a shadow, dragged by its
/// background. Borderless windows can't become key by default, which would break
/// Esc and click-away dismissal, so this one opts in.
final class BorderlessCardWindow: NSWindow {
    init<V: View>(content: V, size: NSSize, cornerRadius: CGFloat = 16) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true

        let host = NSHostingView(rootView: content)
        host.frame = NSRect(origin: .zero, size: size)
        host.wantsLayer = true
        host.layer?.cornerRadius = cornerRadius
        host.layer?.cornerCurve = .continuous
        host.layer?.masksToBounds = true
        contentView = host
        center()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}
