import PluckCore
import PluckSync
import SwiftUI
import UniformTypeIdentifiers

/// The history: search, tap to copy, swipe to pin or delete.
struct HistoryScreen: View {
    @ObservedObject var store: PhoneStore
    @AppStorage(PhonePref.syncEnabled) private var syncEnabled = false
    @State private var query = ""
    @State private var showSettings = false
    @State private var toast: String?

    private var results: [ClipEntry] { store.history.search(query) }

    var body: some View {
        NavigationStack {
            List {
                if !syncEnabled, store.sync != nil, query.isEmpty {
                    Section { syncPrompt }
                }
                let pinned = results.filter(\.pinned)
                if !pinned.isEmpty {
                    Section("Pinned") { ForEach(pinned) { row($0) } }
                }
                let recent = results.filter { !$0.pinned }
                Section(pinned.isEmpty ? "" : "Recent") { ForEach(recent) { row($0) } }
            }
            .listStyle(.insetGrouped)
            .overlay { if results.isEmpty { emptyState } }
            .searchable(text: $query, prompt: "Search copies")
            .refreshable { store.sync?.fetchNow() }
            .navigationTitle("Pluck")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // The system Paste button reads the clipboard without asking.
                    PasteButton(supportedContentTypes: [.image, .plainText]) { providers in
                        store.add(pasted: providers)
                        show("Saved")
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.capsule)
                    .tint(.pluckYellow)
                }
            }
            .sheet(isPresented: $showSettings) { SettingsScreen(store: store) }
            .overlay(alignment: .bottom) { toastView }
        }
    }

    private func row(_ entry: ClipEntry) -> some View {
        Button {
            store.copy(entry)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            show("Copied")
        } label: {
            ClipRow(store: store, entry: entry)
        }
        .foregroundStyle(.primary)
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { store.remove(entry) } label: { Label("Delete", systemImage: "trash") }
        }
        .swipeActions(edge: .leading) {
            Button { store.togglePin(entry) } label: {
                Label(entry.pinned ? "Unpin" : "Pin", systemImage: entry.pinned ? "pin.slash" : "pin")
            }
            .tint(.orange)
        }
        .contextMenu {
            Button { store.copy(entry); show("Copied") } label: { Label("Copy", systemImage: "doc.on.doc") }
            if !entry.isImage {
                ShareLink(item: entry.text) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            Button { store.togglePin(entry) } label: {
                Label(entry.pinned ? "Unpin" : "Pin", systemImage: entry.pinned ? "pin.slash" : "pin")
            }
            Button(role: .destructive) { store.remove(entry) } label: { Label("Delete", systemImage: "trash") }
        }
    }

    private var syncPrompt: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("See your Mac's copies here", systemImage: "icloud").font(.headline)
            Text("Turn on iCloud sync here and in Pluck on your Mac (Settings → iCloud). Copies are encrypted with a key only your devices have.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("Turn On iCloud Sync") { syncEnabled = true }
                .buttonStyle(.borderedProminent)
                .tint(.pluckYellow)
                .foregroundStyle(Color(red: 0.106, green: 0.11, blue: 0.133))
                .padding(.top, 4)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder private var emptyState: some View {
        if !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if syncEnabled || store.sync == nil {
            ContentUnavailableView {
                Label("No copies yet", systemImage: "doc.on.clipboard")
            } description: {
                Text("Copies from your Mac appear here. To save something from this device, tap Paste above, or share it to Pluck.")
            }
        }
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            Text(toast)
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 24)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func show(_ message: String) {
        withAnimation(.spring(duration: 0.25)) { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation { if toast == message { toast = nil } }
        }
    }
}

struct ClipRow: View {
    @ObservedObject var store: PhoneStore
    let entry: ClipEntry
    @State private var thumbnail: UIImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let image = entry.image {
                Group {
                    if let thumb = thumbnail ?? store.cachedThumbnail(image) {
                        Image(uiImage: thumb).resizable().scaledToFit()
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(.quaternary).aspectRatio(1.6, contentMode: .fit)
                    }
                }
                .frame(maxHeight: 160, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .task(id: image.hash) { thumbnail = await store.thumbnail(image) }
            } else {
                Text(entry.text.trimmingCharacters(in: .whitespacesAndNewlines))
                    .lineLimit(4)
                    .font(.body)
            }
            HStack(spacing: 6) {
                if entry.pinned { Image(systemName: "pin.fill").foregroundStyle(.orange) }
                Text(caption).foregroundStyle(.secondary)
            }
            .font(.caption)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    private var caption: String {
        var parts: [String] = []
        if let image = entry.image { parts.append(image.dimensions) }
        if let source = SourceName.name(for: entry.appBundleID) { parts.append(source) }
        parts.append(entry.date.formatted(.relative(presentation: .named)))
        return parts.joined(separator: " · ")
    }
}
