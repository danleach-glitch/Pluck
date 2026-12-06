import PluckSync
import SwiftUI

struct SettingsScreen: View {
    @ObservedObject var store: PhoneStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PhonePref.syncEnabled) private var syncEnabled = false
    @AppStorage(PhonePref.historyLimit) private var historyLimit = 25
    @AppStorage(PhonePref.autoDeleteHours) private var autoDeleteHours = 0
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var deleteError: String?

    var body: some View {
        NavigationStack {
            Form {
                if let sync = store.sync {
                    SyncSection(sync: sync, syncEnabled: $syncEnabled)
                }

                Section {
                    Picker("Remember", selection: $historyLimit) {
                        ForEach(PhonePref.historyLimitChoices, id: \.self) { Text("\($0) copies").tag($0) }
                    }
                    Picker("Delete copies", selection: $autoDeleteHours) {
                        ForEach(PhonePref.autoDeleteChoices, id: \.hours) { Text($0.label).tag($0.hours) }
                    }
                    Button("Clear History…", role: .destructive) { confirmClear = true }
                        .disabled(store.history.recent.isEmpty)
                } header: {
                    Text("History")
                } footer: {
                    Text("Pinned copies are kept. History is encrypted on this device.")
                }

                Section("Saving from other apps") {
                    Label("Tap Paste at the top of the list to save what you copied.", systemImage: "doc.on.clipboard")
                    Label("Share text, a link or an image, then choose Save to Pluck.", systemImage: "square.and.arrow.up")
                    Label("In Shortcuts, use Get Clipboard, then Save to Pluck. Run it with Back Tap or the Action button.", systemImage: "square.2.layers.3d")
                }
                .font(.subheadline)

                if store.sync != nil {
                    Section {
                        Button("Delete from iCloud…", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text(deleteError ?? "Turns sync off and deletes the synced history from iCloud, for all your devices. Copies on this device stay.")
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Clear all saved copies?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear History", role: .destructive) { store.clearUnpinned() }
            } message: {
                Text("Pinned copies are kept. With iCloud sync on, they're cleared on your other devices too.")
            }
            .confirmationDialog("Delete the synced history from iCloud?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete from iCloud", role: .destructive) {
                    Task {
                        do { try await store.deleteCloudData(); deleteError = nil }
                        catch { deleteError = "Couldn't delete: \(error.localizedDescription)" }
                    }
                }
            }
        }
    }
}

private struct SyncSection: View {
    @ObservedObject var sync: CloudSync
    @Binding var syncEnabled: Bool

    var body: some View {
        Section {
            Toggle(isOn: $syncEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sync with iCloud")
                    Text(statusText).font(.caption).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("iCloud")
        } footer: {
            Text("Keeps the same history here and in Pluck on your Mac. Each copy is encrypted with a key only your devices have, kept in iCloud Keychain; Apple can't read them. Deleting a copy deletes it everywhere, and if your devices keep different numbers of copies, the smaller number applies.")
        }
    }

    private var statusText: String {
        guard syncEnabled else { return "Off. Nothing leaves this device." }
        switch sync.status {
        case .off, .starting: return "Starting…"
        case .unavailable: return "This build can't use iCloud."
        case .noAccount: return "Sign in to iCloud in the Settings app to sync."
        case .waitingForKey: return "Waiting for the sync key from your other device. Check that iCloud Keychain is on."
        case .keyMismatch: return "This device's sync key doesn't match. Waiting for iCloud Keychain; or delete from iCloud below and turn sync on again."
        case .syncing: return "Syncing…"
        case .upToDate(let date): return "Up to date, \(date.formatted(date: .omitted, time: .shortened))"
        case .failed(let reason): return "Couldn't sync: \(reason). Pluck will try again."
        }
    }
}
