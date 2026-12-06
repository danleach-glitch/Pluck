import SwiftUI
import PluckCore
import PluckSync

/// Settings → iCloud: turn sync with the iPhone app on or off, see how it's going,
/// and delete the synced copy from iCloud.
struct SyncSettingsView: View {
    @ObservedObject var store: PluckStore
    @ObservedObject var sync: CloudSync
    @AppStorage(Pref.syncEnabled) private var syncEnabled = false
    @State private var confirmDelete = false
    @State private var deleteError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Keep the same history on your Mac and the Pluck app on your iPhone or iPad, through your iCloud.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 4)

            card {
                SettingRow(symbol: "icloud", tint: .blue, title: "Sync with iCloud", caption: statusText) {
                    Toggle("", isOn: $syncEnabled).labelsHidden().toggleStyle(.switch)
                }
                if syncEnabled, sync.status == .keyMismatch {
                    Divider().padding(.leading, 52)
                    SettingRow(symbol: "key", tint: .orange, title: "Start sync over",
                               caption: "Deletes the synced history from iCloud and makes a new key. History on each device stays.") {
                        Button("Start Over") { Task { await startOver() } }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                bullet("lock.shield", "Each copy is encrypted on this Mac with a key only your devices have, kept in iCloud Keychain. Apple stores the encrypted copies but can't read them.")
                bullet("arrow.triangle.2.circlepath", "Deleting or clearing a copy deletes it everywhere. If your devices keep different numbers of copies, the smaller number applies.")
                bullet("photo", "Images count against your iCloud storage.")
            }
            .padding(.horizontal, 4)

            Spacer()

            card {
                SettingRow(symbol: "trash", tint: .red, title: "Delete from iCloud",
                           caption: deleteError ?? "Turns sync off and deletes the synced history from iCloud. Copies on this Mac stay.") {
                    if confirmDelete {
                        HStack(spacing: 6) {
                            Button("Cancel") { confirmDelete = false }
                            Button("Delete") { Task { await deleteFromICloud() } }
                                .tint(.red).buttonStyle(.borderedProminent)
                        }
                    } else {
                        Button("Delete…") { confirmDelete = true }
                    }
                }
            }
        }
    }

    private var statusText: String {
        guard syncEnabled else { return "Off. Nothing leaves this Mac." }
        switch sync.status {
        case .off, .starting: return "Starting…"
        case .unavailable: return "This build of Pluck can't use iCloud."
        case .noAccount: return "Sign in to iCloud in System Settings to sync."
        case .waitingForKey: return "Waiting for the sync key from your other device. Check that iCloud Keychain is on there and on this Mac."
        case .keyMismatch: return "This Mac's sync key doesn't match your other devices'. Waiting for iCloud Keychain, or start over below."
        case .syncing: return "Syncing…"
        case .upToDate(let date): return "Up to date, \(date.formatted(date: .omitted, time: .shortened))"
        case .failed(let reason): return "Couldn't sync: \(reason). Pluck will try again."
        }
    }

    private func deleteFromICloud() async {
        confirmDelete = false
        do {
            try await store.deleteCloudData()
            deleteError = nil
        } catch {
            deleteError = "Couldn't delete: \(error.localizedDescription)"
        }
    }

    private func startOver() async {
        await deleteFromICloud()
        syncEnabled = true
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 16)
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
    }
}
