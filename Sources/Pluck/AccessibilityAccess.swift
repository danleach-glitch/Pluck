import AppKit
import SwiftUI

/// Getting Accessibility access. A direct download can show the system prompt.
/// The App Store build runs in Apple's sandbox, where macOS doesn't list the app
/// in Accessibility settings, so it shows Pluck's own guide to adding it by hand.
@MainActor
enum AccessibilityAccess {
    static let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    static var isSandboxed: Bool { ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil }

    /// Set by the app delegate: opens the guide window.
    static var showGuide: () -> Void = {}

    /// Called from the panel's and Settings' "needs access" controls.
    static func request() {
        if isSandboxed { showGuide(); return }
        resetStaleEntry()
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        NSWorkspace.shared.open(settingsURL)
    }

    /// A Pluck signed differently (App Store, TestFlight, a local build) leaves an
    /// entry in the list that looks switched on but doesn't match this copy, and
    /// flipping its switch doesn't help. Clearing Pluck's entry first means the
    /// prompt adds this copy fresh. Only possible outside the sandbox.
    private static func resetStaleEntry() {
        guard !isSandboxed, let id = Bundle.main.bundleIdentifier else { return }
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        reset.arguments = ["reset", "Accessibility", id]
        try? reset.run()
        reset.waitUntilExit()
    }

    /// At launch, when access is missing.
    static func requestAtLaunch() {
        if isSandboxed {
            showGuide()
        } else {
            resetStaleEntry()
            AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
    }
}

/// Step-by-step guide to adding Pluck in Accessibility settings. Closes itself
/// once macOS reports access.
struct AccessibilityGuideView: View {
    @ObservedObject var store: PluckStore
    let close: () -> Void

    static let size = NSSize(width: 420, height: 460)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                        .frame(width: 26, height: 26).background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
            }
            Text("One step to get started")
                .font(.system(size: 22, weight: .bold)).tracking(-0.3)
                .padding(.top, 16)
            Text("Pluck needs Accessibility access to copy the text you select. macOS doesn't list Pluck by itself, so add it once:")
                .font(.system(size: 13)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            VStack(alignment: .leading, spacing: 12) {
                step(1, "Click **Open Accessibility Settings** below.")
                step(2, "Click **+** under the list of apps.")
                step(3, "Choose **Pluck** in Applications, then click **Open**.")
                step(4, "Make sure the switch next to Pluck is on.")
            }
            .padding(.top, 20)

            Text("Or drag Pluck from the Finder straight into the list.")
                .font(.system(size: 12)).foregroundStyle(.secondary)
                .padding(.top, 14)

            Spacer(minLength: 16)

            HStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                } label: {
                    Text("Show Pluck in Finder").font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.08)))
                        .contentShape(Rectangle())
                }
                Button {
                    NSWorkspace.shared.open(AccessibilityAccess.settingsURL)
                } label: {
                    Text("Open Accessibility Settings").font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.pluckInk)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.pluckYellow))
                        .contentShape(Rectangle())
                }
                .keyboardShortcut(.defaultAction)
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                if store.accessibilityAllowed {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("All set. Select some text to try it.")
                } else {
                    ProgressView().controlSize(.small)
                    Text("Waiting for access…")
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 16)
        }
        .padding(26)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(nsColor: .windowBackgroundColor))
        .gesture(WindowDragGesture())
        .onChange(of: store.accessibilityAllowed) { _, allowed in
            if allowed { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: close) }
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.pluckInk)
                .frame(width: 22, height: 22).background(Circle().fill(Color.pluckYellow))
            Text(text).font(.system(size: 14))
        }
    }
}
