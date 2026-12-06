import PluckSync
import SwiftUI

/// Settings on paper, like the Mac's: a big title, then plain rows between hairlines.
struct SettingsScreen: View {
    @ObservedObject var store: PhoneStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage(PhonePref.syncEnabled) private var syncEnabled = false
    @AppStorage(PhonePref.historyLimit) private var historyLimit = 25
    @AppStorage(PhonePref.autoDeleteHours) private var autoDeleteHours = 0
    @State private var confirmClear = false
    @State private var confirmDelete = false
    @State private var deleteError: String?
    @State private var showOnboarding = false
    @State private var showAbout = ProcessInfo.processInfo.arguments.contains("-PluckShowAbout")

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 22) {

                if let sync = store.sync {
                    SyncSection(sync: sync, syncEnabled: $syncEnabled)
                }

                SettingsGroup {
                    TileRow(symbol: "clock.arrow.circlepath", tint: .blue, title: "Remember") {
                        HStack(spacing: 16) {
                            ForEach(PhonePref.historyLimitChoices, id: \.self) { n in
                                Button { historyLimit = n } label: {
                                    PaperFilterLabel(title: "\(n)", on: historyLimit == n, size: 16)
                                        .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    TileRow(symbol: "timer", tint: .orange, title: "Delete copies", caption: "Pinned copies are kept.") {
                        Menu {
                            Picker("", selection: $autoDeleteHours) {
                                ForEach(PhonePref.autoDeleteChoices, id: \.hours) { Text($0.label).tag($0.hours) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(PhonePref.autoDeleteChoices.first { $0.hours == autoDeleteHours }?.label ?? "")
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.primary)
                        }
                        .fixedSize()
                    }
                    TileRow(symbol: "trash", tint: .red, title: "Clear history",
                            caption: countCaption) {
                        Button("Clear") { confirmClear = true }
                            .buttonStyle(PaperButtonStyle(destructive: true))
                            .disabled(store.history.recent.isEmpty)
                    }
                } header: { label("History") }

                SettingsGroup {
                    let ready = KeyboardStatus.hasFullAccess
                    let added = ready || KeyboardStatus.isAdded
                    TileRow(symbol: "keyboard", tint: .pluckYellow, glyph: .onYellow, title: "Pluck keyboard",
                            caption: ready || !added ? "Type a copy into any app."
                                : "Turned on. Switch to it once in any app to finish.") {
                        StatusDot(text: ready ? "Ready" : added ? "On" : "Not set up",
                                  color: ready || added ? .green : .orange)
                    }
                    if !added {
                        VStack(alignment: .leading, spacing: 6) {
                            step(1, "Open Settings, then Keyboards")
                            step(2, "Turn on Pluck")
                            step(3, "Turn on Allow Full Access, so it can read your history. Nothing is sent anywhere.")
                        }
                        .padding(.vertical, 4)
                        Button { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } } label: {
                            Text("Open Settings")
                        }
                        .buttonStyle(PaperButtonStyle())
                    }
                } header: { label("Keyboard") }

                SettingsGroup {
                    TileRow(symbol: "doc.on.clipboard", tint: .indigo, title: "Add to Pluck",
                            caption: "Tap Add to Pluck at the bottom of the list to save what you copied.") { EmptyView() }
                    TileRow(symbol: "square.and.arrow.up", tint: .blue, title: "Share sheet",
                            caption: "Share text, a link or an image and choose Save to Pluck.") { EmptyView() }
                    TileRow(symbol: "square.2.layers.3d.fill", tint: .purple, title: "Shortcuts",
                            caption: "Get Clipboard, then Save to Pluck. Run it with Back Tap or the Action button.") { EmptyView() }
                    Button { showOnboarding = true } label: {
                        TileRow(symbol: "sparkles", tint: .pluckYellow, glyph: .onYellow, title: "How Pluck Works") {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                } header: { label("Saving from other apps") }

                SettingsGroup {
                    Button { showAbout = true } label: {
                        TileRow(symbol: "info", tint: .gray, title: "About Pluck", caption: versionText) {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                }

                if store.sync != nil {
                    SettingsGroup {
                        TileRow(symbol: "icloud.slash", tint: .red, title: "Delete from iCloud",
                                caption: deleteError ?? "Turns sync off and deletes the synced history from iCloud for all your devices. Copies here stay.") {
                            Button("Delete…") { confirmDelete = true }
                                .buttonStyle(PaperButtonStyle(destructive: true))
                        }
                    }
                }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 34)
                .frame(maxWidth: Layout.columnWidth)
                .frame(maxWidth: .infinity)
            }
            }
            .background(Color.flat)
            // No Done button: drag the sheet down to close it.
            .toolbar(.hidden, for: .navigationBar)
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
            // About slides in within this sheet (no sheet on a sheet). There's no
            // back button: swipe from the left edge, or drag down to close.
            .navigationDestination(isPresented: $showAbout) {
                AboutScreen().toolbar(.hidden, for: .navigationBar)
            }
            .fullScreenCover(isPresented: $showOnboarding) {
                OnboardingScreen(store: store) { showOnboarding = false }
            }
        }
    }

    private var countCaption: String {
        let n = store.history.recent.count
        return (n == 1 ? "1 copy" : "\(n) copies") + " saved, encrypted on this device"
    }

    /// The top of the sheet: a big title and the version, on paper.
    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Settings")
                .font(.system(size: 36, weight: .black)).tracking(-1.6)
            Text(versionText)
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.top, 30)
        .padding(.bottom, 4)
        .frame(maxWidth: Layout.columnWidth, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        return "Pluck \(v)"
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.caption.weight(.bold))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.primary.opacity(0.08)))
            Text(text).font(.subheadline).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func label(_ text: String) -> some View {
        SectionTag(text: text).textCase(nil)
    }
}

private struct SyncSection: View {
    @ObservedObject var sync: CloudSync
    @Binding var syncEnabled: Bool

    var body: some View {
        SettingsGroup {
            TileRow(symbol: "icloud", tint: .blue, title: "Sync with iCloud", caption: statusText) {
                Toggle("", isOn: $syncEnabled).labelsHidden().tint(.pluckYellow)
            }
            if syncEnabled {
                VStack(alignment: .leading, spacing: 8) {
                    bullet("lock.shield", "Encrypted on this device with a key only your devices have, kept in iCloud Keychain. Apple can't read your copies.")
                    bullet("arrow.triangle.2.circlepath", "Deleting a copy deletes it everywhere. If your devices keep different numbers of copies, the smaller number applies.")
                }
                .padding(.vertical, 4)
            }
        } header: {
            SectionTag(text: "iCloud").textCase(nil)
        } footer: {
            if !syncEnabled {
                Text("Keeps the same history here and in Pluck on your Mac. Turn it on in both.")
            }
        }
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var statusText: String {
        guard syncEnabled else { return "Off. Nothing leaves this device." }
        switch sync.status {
        case .off, .starting: return "Starting…"
        case .unavailable: return "This build can't use iCloud."
        case .noAccount: return "Sign in to iCloud in the Settings app to sync."
        case .waitingForKey: return "Waiting for the sync key from your other device. Check that iCloud Keychain is on there and on this device."
        case .keyMismatch: return "This device's sync key doesn't match. Waiting for iCloud Keychain, or delete from iCloud below and turn sync on again."
        case .syncing: return "Syncing…"
        case .upToDate(let date): return "Up to date, \(date.formatted(date: .omitted, time: .shortened))"
        case .failed(let reason): return "Couldn't sync: \(reason). Pluck will try again."
        }
    }
}

/// A Settings row like the Mac's `SettingRow`: icon, title, caption, control.
struct TileRow<Trailing: View>: View {
    let symbol: String
    let tint: Color
    var glyph: Color = .white
    let title: String
    var caption: String? = nil
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        // Paper: a small grey line icon, the words, the control. No tiles.
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let caption {
                    Text(caption).font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

/// A Settings section: a tag above, rows between hairlines, optional small
/// print below. No boxes.
struct SettingsGroup<Content: View, Header: View, Footer: View>: View {
    @ViewBuilder let content: () -> Content
    @ViewBuilder let header: () -> Header
    @ViewBuilder let footer: () -> Footer

    init(@ViewBuilder content: @escaping () -> Content,
         @ViewBuilder header: @escaping () -> Header,
         @ViewBuilder footer: @escaping () -> Footer) {
        self.content = content; self.header = header; self.footer = footer
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header()
            VStack(spacing: 0) {
                _VariadicView.Tree(DividedRows()) { content() }
                Rectangle().fill(Color.paperLine).frame(height: 1)
            }
            footer()
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }
}

extension SettingsGroup where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content) {
        self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
    }
}

extension SettingsGroup where Footer == EmptyView {
    init(@ViewBuilder content: @escaping () -> Content, @ViewBuilder header: @escaping () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

/// Lays rows out with a hairline between each.
private struct DividedRows: _VariadicView_UnaryViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        VStack(spacing: 0) {
            ForEach(children) { child in
                child
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if child.id != last { Rectangle().fill(Color.paperLine).frame(height: 1) }
            }
        }
    }
}

/// A coloured dot and a word, such as the keyboard's "Ready".
struct StatusDot: View {
    let text: String
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.subheadline).foregroundStyle(.secondary)
        }
        .fixedSize()
    }
}
