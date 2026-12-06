import AppKit
import ApplicationServices
import PluckCore

/// Watches mouse gestures that usually select text (drag, double/triple click, shift-click)
/// and copies the selection to the clipboard.
final class SelectionWatcher {
    var isEnabled = true
    /// When an app doesn't expose its selection over Accessibility, send ⌘C instead.
    var useCopyFallback = true
    /// Apps where selecting text never copies.
    var exclusions = AppExclusions(bundleIDs: [])

    /// Finder is skipped: clicking or dragging over icons selects files, not text,
    /// yet Finder reports the icon's name as selected text. Copying it would
    /// replace files the user just copied. ⌘C in Finder is still saved by the
    /// pasteboard monitor.
    static let skippedApps: Set<String> = ["com.apple.finder"]

    private var downMonitor: Any?
    private var upMonitor: Any?
    private var mouseDownPoint: NSPoint = .zero
    private let minDragDistance: CGFloat = 4

    func start() {
        downMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            self?.mouseDownPoint = NSEvent.mouseLocation
            _ = event
        }
        upMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] event in
            self?.handleMouseUp(event)
        }
    }

    func stop() {
        [downMonitor, upMonitor].compactMap { $0 }.forEach(NSEvent.removeMonitor)
        downMonitor = nil
        upMonitor = nil
    }

    private func handleMouseUp(_ event: NSEvent) {
        guard isEnabled, AXIsProcessTrusted() else { return }

        let up = NSEvent.mouseLocation
        let dragged = hypot(up.x - mouseDownPoint.x, up.y - mouseDownPoint.y) >= minDragDistance
        let multiClick = event.clickCount >= 2
        let shiftClick = event.modifierFlags.contains(.shift)
        guard dragged || multiClick || shiftClick else { return }

        // The app the selection was made in. If a different app is in front by the
        // time we act, do nothing, so ⌘C can never land in the wrong app.
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }

        // Let the target app finish updating its selection first.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.copySelection(expectedPID: pid)
        }
    }

    private static func isFrontmost(_ pid: pid_t) -> Bool {
        NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    }

    private func copySelection(expectedPID: pid_t) {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier == expectedPID,
              app.bundleIdentifier != Bundle.main.bundleIdentifier,
              !exclusions.isExcluded(app.bundleIdentifier),
              !Self.skippedApps.contains(app.bundleIdentifier ?? "") else { return }

        switch Self.selectedText(pid: app.processIdentifier) {
        case .text(let text):
            let pb = NSPasteboard.general
            if pb.string(forType: .string) != text {
                pb.clearContents()
                pb.setString(text, forType: .string)
            }
        case .nothingSelected:
            break
        case .unsupported:
            // Re-check right before the keystroke: reading the selection takes time.
            if useCopyFallback, Self.isFrontmost(expectedPID) { Self.sendCommandC() }
        }
    }

    enum Selection { case text(String), nothingSelected, unsupported }

    static func selectedText(pid: pid_t) -> Selection {
        let appElement = AXUIElementCreateApplication(pid)
        // Chromium and Electron apps only build their accessibility tree when asked.
        AXUIElementSetAttributeValue(appElement, "AXManualAccessibility" as CFString, kCFBooleanTrue)

        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(appElement, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return .unsupported
        }
        let element = focused as! AXUIElement

        // Never read, or ⌘C, a password field.
        if SecureField.isSecure(role: stringAttribute(element, kAXRoleAttribute),
                                subrole: stringAttribute(element, kAXSubroleAttribute)) {
            return .nothingSelected
        }

        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value)
        switch result {
        case .success:
            if let text = value as? String, !text.isEmpty { return .text(text) }
            return .nothingSelected
        case .attributeUnsupported, .noValue:
            // Focused element isn't a text element (e.g. a Finder list); don't guess.
            return isTextRole(element) ? .unsupported : .nothingSelected
        default:
            return .unsupported
        }
    }

    private static func stringAttribute(_ element: AXUIElement, _ name: String) -> String? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value as? String
    }

    private static func isTextRole(_ element: AXUIElement) -> Bool {
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let textRoles: Set<String> = [
            kAXTextAreaRole, kAXTextFieldRole, kAXStaticTextRole, "AXWebArea",
        ]
        return (role as? String).map(textRoles.contains) ?? false
    }

    private static func sendCommandC() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let cKey: CGKeyCode = 8
        let down = CGEvent(keyboardEventSource: source, virtualKey: cKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: cKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
