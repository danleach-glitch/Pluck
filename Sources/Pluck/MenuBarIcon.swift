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
}
