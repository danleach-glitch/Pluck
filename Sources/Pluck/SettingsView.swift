import SwiftUI
import Combine
import ServiceManagement
import ApplicationServices

struct SettingsView: View {
    let clearHistory: () -> Void

    @AppStorage(Pref.autoCopy) private var autoCopy = true
    @AppStorage(Pref.fallback) private var fallback = true
    @AppStorage(Pref.historyLimit) private var historyLimit = 25
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var accessibilityAllowed = AXIsProcessTrusted()
    @State private var confirmClear = false

    private let accessibilityTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                Toggle("Copy text when you select it", isOn: $autoCopy)
                Toggle("Press ⌘C in apps that hide their selection", isOn: $fallback)
                    .disabled(!autoCopy)
            } header: {
                Text("Copying")
            } footer: {
                Text("Some apps don't share selected text with macOS. For those, Pluck presses ⌘C for you.")
                    .foregroundStyle(.secondary)
            }

            Section("History") {
                Picker("Remember", selection: $historyLimit) {
                    ForEach(Pref.historyLimitChoices, id: \.self) { Text("\($0) copies").tag($0) }
                }
                LabeledContent("Saved copies") {
                    Button("Clear History…", role: .destructive) { confirmClear = true }
                }
            }

            Section("General") {
                Toggle("Open Pluck at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in setOpenAtLogin(on) }
                if let loginError {
                    Text(loginError).font(.callout).foregroundStyle(.red)
                }
                LabeledContent("Accessibility access") {
                    if accessibilityAllowed {
                        Label("Allowed", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Open System Settings…") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .onReceive(accessibilityTimer) { _ in accessibilityAllowed = AXIsProcessTrusted() }
        .confirmationDialog("Clear all saved copies?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive, action: clearHistory)
        } message: {
            Text("This can't be undone. What's on the clipboard now stays there.")
        }
    }

    private func setOpenAtLogin(_ on: Bool) {
        let service = SMAppService.mainApp
        // Runs again when a failure flips the toggle back; nothing to do then.
        guard on != (service.status == .enabled) else { return }
        do {
            if on { try service.register() } else { try service.unregister() }
            loginError = service.status == .requiresApproval
                ? "Approve Pluck in System Settings → General → Login Items."
                : nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription)"
        }
        openAtLogin = service.status == .enabled
    }
}
