import AppKit

/// The "Pulled line" menu bar glyph: text lines with one bar shifted out.
/// A template image, so macOS tints it for light and dark menu bars.
enum MenuBarIcon {
    static func make() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.set()
            for (y, x2) in [(3.5, 14.0), (12.5, 14.0), (16.0, 9.0)] as [(CGFloat, CGFloat)] {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: 2, y: y))
                line.line(to: NSPoint(x: x2, y: y))
                line.lineWidth = 1.6
                line.lineCapStyle = .round
                line.stroke()
            }
            NSBezierPath(roundedRect: NSRect(x: 4, y: 6, width: 12.5, height: 3.6), xRadius: 1.8, yRadius: 1.8).fill()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Pluck"
        return image
    }

    /// Marks the item that's on the clipboard now: a highlighter-yellow dot
    /// in the menu's state column, in place of the default check mark.
    static let currentDot: NSImage = {
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { _ in
            NSColor(srgbRed: 1, green: 0.85, blue: 0.29, alpha: 1).setFill()
            NSBezierPath(ovalIn: NSRect(x: 2, y: 2, width: 8, height: 8)).fill()
            return true
        }
        image.accessibilityDescription = "On clipboard"
        return image
    }()
}
