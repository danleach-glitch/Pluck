import PluckCore
import PluckSync
import SwiftUI
import UniformTypeIdentifiers

/// The history, laid out like the Mac's menu bar panel: a header, a search
/// field, pinned and recent copies, and a + to add what you copied.
struct HistoryScreen: View {
    @ObservedObject var store: PhoneStore
    @AppStorage(PhonePref.syncEnabled) private var syncEnabled = false
    @State private var query = ""
    @State private var scrollToTop = 0
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSettings = ProcessInfo.processInfo.arguments.contains("-PluckShowSettings")
    @State private var toast: String?
    @State private var viewing: ClipEntry?
    @FocusState private var searchFocused: Bool

    @State private var kindFilter: ClipKind?
    private var results: [ClipEntry] {
        let found = store.history.search(query)
        guard let kindFilter else { return found }
        return found.filter { $0.kind == kindFilter }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
            headerBand
            ScrollViewReader { proxy in
            List {
                if !syncEnabled, store.sync != nil, query.isEmpty, !Self.demoSynced {
                    syncPrompt
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 10, trailing: 20))
                }

                // Rows on paper, a hairline between each; pinned first, with a yellow pin.
                ForEach(results.filter(\.pinned) + results.filter { !$0.pinned }) { row($0) }
                if results.isEmpty {
                    emptyState
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                Color.clear.frame(height: 70).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .contentMargins(.top, 0, for: .scrollContent)
            .scrollContentBackground(.hidden)
            // iPad: one readable column, not the full width of the screen.
            .frame(maxWidth: Layout.columnWidth)
            .frame(maxWidth: .infinity)
            // A tapped copy moves to the top of the list: follow it there.
            .onChange(of: scrollToTop) {
                guard let first = results.first?.id else { return }
                withAnimation(.snappy) { proxy.scrollTo(first, anchor: .top) }
            }
            }
            }
            .background(Color.flat)
            .background { shortcuts }
            .sheet(item: $viewing) { entry in
                ClipDetail(entry: entry) { store.copy(entry); show("Copied") }
            }
            .scrollDismissesKeyboard(.immediately)
            .refreshable { store.sync?.fetchNow() }
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) { if !searchFocused { bottomBar } }
            .overlay(alignment: .top) { toastView }
            .sheet(isPresented: $showSettings) { SettingsScreen(store: store).presentationDragIndicator(.visible) }
            #if DEBUG
            // -PluckFocusSearch: open with the keyboard up, to check the Pluck keyboard.
            .task {
                if ProcessInfo.processInfo.arguments.contains("-PluckFocusSearch") {
                    try? await Task.sleep(for: .seconds(0.6))
                    searchFocused = true
                }
            }
            #endif
        }
    }

    /// Screenshots: -PluckDemoSynced shows the header as if iCloud sync were on.
    #if DEBUG
    static let demoSynced = ProcessInfo.processInfo.arguments.contains("-PluckDemoSynced")
    #else
    static let demoSynced = false
    #endif

    // MARK: Header

    /// Paper: "Pluck." with the sync status and Settings, an underlined search
    /// line, then the type filters as words. No blocks of colour.
    private var headerBand: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 12) {
                PaperWordmark(size: 32)
                Spacer()
                if Self.demoSynced {
                    HStack(spacing: 6) {
                        Circle().fill(.green).frame(width: 7, height: 7)
                        Text("Synced").font(.footnote).foregroundStyle(.secondary)
                    }
                } else if let sync = store.sync, syncEnabled { SyncStatusText(sync: sync) }
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 19))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            SearchField(text: $query, focused: $searchFocused)
                .padding(.top, 6)
            kindFilters.padding(.top, 14)
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 12)
        .frame(maxWidth: Layout.columnWidth)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.paperLine).frame(height: 1) }
    }

    // MARK: Rows

    private func row(_ entry: ClipEntry) -> some View {
        Button {
            store.copy(entry)
            if !entry.pinned { scrollToTop += 1 }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            show(entry.isImage ? "Image copied" : "Copied")
        } label: {
            ClipRow(store: store, entry: entry, onClipboard: store.isOnClipboard(entry))
        }
        .buttonStyle(RowButtonStyle())
        .listRowInsets(EdgeInsets())
        .listRowSeparatorTint(Color.paperLine)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        // The copy on the clipboard: solid yellow by day, lifted grey at night.
        .listRowBackground(store.isOnClipboard(entry) ? Color.paperSelected : Color.clear)
        // Icons only (VoiceOver still reads the names). Explicit tints, or the
        // app's yellow accent would colour Delete.
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { store.remove(entry) } label: {
                Image(systemName: "trash").accessibilityLabel("Delete")
            }
            .tint(.red)
        }
        .swipeActions(edge: .leading) {
            Button { store.togglePin(entry) } label: {
                Image(systemName: entry.pinned ? "pin.slash" : "pin").accessibilityLabel(entry.pinned ? "Unpin" : "Pin")
            }
            .tint(.orange)
        }
        .contextMenu {
            Button { store.copy(entry); show("Copied") } label: { Label("Copy", systemImage: "doc.on.doc") }
            if !entry.isImage {
                Button { viewing = entry } label: { Label("View", systemImage: "text.viewfinder") }
                ShareLink(item: entry.text) { Label("Share", systemImage: "square.and.arrow.up") }
            }
            Button { store.togglePin(entry) } label: {
                Label(entry.pinned ? "Unpin" : "Pin", systemImage: entry.pinned ? "pin.slash" : "pin")
            }
            Button(role: .destructive) { store.remove(entry) } label: { Label("Delete", systemImage: "trash") }
        }
    }

    // MARK: Prompts

    private var syncPrompt: some View {
        PaperNote(text: "Turn on iCloud sync here and in Pluck on your Mac. Copies are encrypted with a key only your devices have.",
                  title: "See your Mac's copies here", action: "Turn on") { syncEnabled = true }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(!query.isEmpty ? "No matches."
                 : kindFilter.map { "No \(Self.filterName($0).lowercased()) yet." } ?? "Nothing yet.")
                .font(.system(size: 28, weight: .black))
                .tracking(-1)
            Text(!query.isEmpty ? "Nothing you copied contains “\(query)”."
                 : syncEnabled ? "Copies from your Mac show up here. Copy something on this device, then tap + to save it."
                 : "Copy something, then tap + to save it. Or share text to Pluck from any app.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 36)
    }

    // MARK: Type filters

    private static let filterKinds: [ClipKind] = [.text, .link, .image, .files]

    static func filterName(_ kind: ClipKind) -> String {
        switch kind {
        case .text: "Text"
        case .link: "Links"
        case .image: "Images"
        case .files: "Files"
        }
    }

    /// All, Text, Links, Images, Files: pills under the search, on the header block.
    private var kindFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                filterPill("All", on: kindFilter == nil) { kindFilter = nil }
                ForEach(Self.filterKinds, id: \.self) { kind in
                    filterPill(Self.filterName(kind), on: kindFilter == kind) {
                        kindFilter = kindFilter == kind ? nil : kind
                    }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func filterPill(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            PaperFilterLabel(title: title, on: on)
                .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Hardware keyboard (iPad)

    /// ⌘F searches and ⌘1–9 copy the nth copy, as on the Mac.
    private var shortcuts: some View {
        let order = results.filter(\.pinned) + results.filter { !$0.pinned }
        return ZStack {
            Button("Search") { searchFocused = true }.keyboardShortcut("f")
            ForEach(0..<min(9, order.count), id: \.self) { i in
                Button("Copy \(i + 1)") {
                    store.copy(order[i])
                    show(order[i].isImage ? "Image copied" : "Copied")
                }
                .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")))
            }
        }
        .opacity(0)
        .accessibilityHidden(true)
    }

    // MARK: Bottom bar and toast

    /// Add to Pluck: a floating yellow circle with a +, bottom right.
    private var bottomBar: some View {
        HStack {
            Spacer()
            // Our own button. Unlike the system Paste button, iOS asks "Allow
            // Paste?" unless Settings > Pluck > Paste from Other Apps is Allow.
            Button {
                let board = UIPasteboard.general
                guard board.hasStrings || board.hasImages || board.hasURLs else {
                    show("Nothing to add. Copy something first.")
                    return
                }
                store.add(pasted: board.itemProviders)
                show("Saved to Pluck")
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.onYellow)
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(Color.pluckYellow))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            .accessibilityLabel("Add to Pluck")
            .accessibilityHint("Saves what you copied")
        }
        .padding(.trailing, 22)
        .padding(.bottom, 8)
        .frame(maxWidth: Layout.columnWidth)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var toastView: some View {
        if let toast {
            HStack(spacing: 8) {
                ClipboardDot()
                Text(toast).font(.system(.subheadline, weight: .semibold))
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func show(_ message: String) {
        withAnimation(.spring(duration: 0.3)) { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(1.3))
            withAnimation(.easeOut(duration: 0.25)) { if toast == message { toast = nil } }
        }
    }
}

func pill(_ text: String, color: Color, symbol: String) -> some View {
    Label(text, systemImage: symbol)
        .font(.caption.weight(.medium))
        .labelStyle(PillLabelStyle(color: color))
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.14)))
}

private struct PillLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 9, weight: .bold)).foregroundStyle(color)
            configuration.title.foregroundStyle(color == .secondary ? Color.secondary : Color.primary)
        }
    }
}

/// Sync at a glance in the header: a coloured dot and a word.
struct SyncStatusText: View {
    @ObservedObject var sync: CloudSync

    var body: some View {
        let (text, color) = look
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
        .fixedSize()
    }

    private var look: (String, Color) {
        switch sync.status {
        case .upToDate: ("Synced", .green)
        case .syncing, .starting, .off: ("Syncing", .blue)
        case .noAccount: ("Sign in to iCloud", .orange)
        case .waitingForKey, .keyMismatch: ("Waiting for key", .orange)
        case .failed: ("Sync paused", .orange)
        case .unavailable: ("On this device only", .secondary)
        }
    }
}

struct SearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        // Paper: an underlined line, no box.
        HStack(spacing: 8) {
            TextField("Search copies", text: $text)
                .font(.system(size: 19))
                .focused(focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .frame(height: 44)
        .overlay(alignment: .bottom) {
            Rectangle().fill(text.isEmpty ? Color.paperLine : Color.primary).frame(height: 1.5)
        }
    }
}

/// A faint wash while a row is pressed.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.06 : 0))
            .contentShape(.contextMenuPreview, Rectangle())
    }
}

struct ClipRow: View {
    @ObservedObject var store: PhoneStore
    let entry: ClipEntry
    let onClipboard: Bool
    @State private var thumbnail: UIImage?
    @Environment(\.colorScheme) private var scheme

    /// On the clipboard by day: solid yellow, so ink text.
    private var yellowRow: Bool { onClipboard && scheme == .light }
    private var ink: Color { yellowRow ? Color.onYellow : Color.primary }
    private var mute: Color { yellowRow ? Color.onYellow.opacity(0.6) : Color.secondary }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: KindTile.symbol(for: entry.kind))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(mute)
                .frame(width: 18)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 4) {
                if let image = entry.image {
                    imagePreview(image)
                } else {
                    titleText
                        .font(.system(size: 16))
                        .lineLimit(2)
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 6) {
                    if onClipboard { OnClipboardMark(onYellow: yellowRow) }
                    Text(entry.meta)
                }
                .font(.system(size: 13))
                .foregroundStyle(mute)
                .lineLimit(1)
            }
            if entry.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .rotationEffect(.degrees(45))
                    .foregroundStyle(yellowRow ? Color.onYellow : Color.paperDot)
                    .padding(.top, 3)
                    .accessibilityLabel("Pinned")
            }
        }
        .accessibilityValue(onClipboard ? "On the clipboard" : "")
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    /// Links show their host, with the rest of the address dimmed.
    private var titleText: Text {
        if let link = entry.linkParts {
            return Text(link.host) + Text(link.rest).foregroundColor(mute)
        }
        return Text(ClipboardHistory.menuTitle(for: entry.text, maxLength: 220))
    }

    private func imagePreview(_ image: ClipImage) -> some View {
        Group {
            if let thumb = thumbnail ?? store.cachedThumbnail(image) {
                Image(uiImage: thumb)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: min(120, CGFloat(image.height)))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(Image(systemName: "photo").foregroundStyle(.tertiary))
                    .frame(width: 96, height: 64)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: image.hash) { thumbnail = await store.thumbnail(image) }
    }
}

/// The whole of a long copy, to read before copying it.
struct ClipDetail: View {
    let entry: ClipEntry
    let copy: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(entry.text)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .background(Color.page)
            .navigationTitle(entry.meta)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Copy") { copy(); dismiss() }.fontWeight(.semibold).tint(.pluckInk)
                }
            }
        }
    }
}
