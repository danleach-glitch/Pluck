import PluckCore
import PluckSync
import SwiftUI
import UniformTypeIdentifiers

/// The history, laid out like the Mac's menu bar panel: a header, a search
/// field, pinned and recent copies, and Add to Pluck at the bottom.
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
                if !syncEnabled, store.sync != nil, query.isEmpty {
                    Section { syncPrompt }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 0, trailing: 16))
                }

                let pinned = results.filter(\.pinned)
                let recent = results.filter { !$0.pinned }
                if !pinned.isEmpty {
                    Section { ForEach(pinned) { row($0) } } header: { sectionLabel("Pinned") }
                }
                if !recent.isEmpty {
                    Section { ForEach(recent) { row($0) } } header: { if !pinned.isEmpty { sectionLabel("Recent") } }
                }
                if results.isEmpty {
                    Section { emptyState }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                Color.clear.frame(height: 70).listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            .listStyle(.plain)
            // The first section sits close under the header.
            .contentMargins(.top, 2, for: .scrollContent)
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

    // MARK: Header

    /// The bold header from the website: a yellow block (black at night) with
    /// the wordmark, sync status, Settings and search.
    private var headerBand: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Wordmark(size: 44)
                statusPill
                Spacer()
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.pluckYellow)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.bandChip))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            SearchField(text: $query, focused: $searchFocused, fill: .onBandField)
            kindFilters.padding(.top, 4)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .frame(maxWidth: Layout.columnWidth)
        .frame(maxWidth: .infinity)
        .background(Color.band.ignoresSafeArea(edges: .top))
    }

    @ViewBuilder private var statusPill: some View {
        if let sync = store.sync, syncEnabled {
            SyncPill(sync: sync)
        } else {
            BandPill(text: "On this device only", dot: Color(white: 0.6))
        }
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
                // On solid yellow the text stays ink, day and night.
                .environment(\.colorScheme, store.isOnClipboard(entry) ? .light : colorScheme)
        }
        .buttonStyle(RowButtonStyle(onClipboard: store.isOnClipboard(entry)))
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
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

    private func sectionLabel(_ text: String) -> some View {
        SectionTag(text: text).textCase(nil)
    }

    // MARK: Prompts

    private var syncPrompt: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "icloud")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.blue.gradient))
            VStack(alignment: .leading, spacing: 6) {
                Text("See your Mac's copies here").font(.system(.subheadline, weight: .semibold))
                Text("Turn on iCloud sync here and in Pluck on your Mac. Copies are encrypted with a key only your devices have.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Turn On iCloud Sync") { syncEnabled = true }
                    .buttonStyle(YellowButtonStyle())
                    .padding(.top, 4)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.blue.opacity(0.08)))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: query.isEmpty ? "doc.on.clipboard" : "magnifyingglass")
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(.tertiary)
            Text(!query.isEmpty ? "No copies match “\(query)”"
                 : kindFilter.map { "No \(Self.filterName($0).lowercased()) yet" } ?? "Nothing copied yet")
                .font(.system(.subheadline, weight: .medium))
            if query.isEmpty, kindFilter == nil {
                Text(syncEnabled ? "Copies from your Mac show up here. Copy something on this device, then tap Add to Pluck to save it."
                                 : "Copy something, then tap Add to Pluck to save it. Or share text to Pluck from any app.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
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
            HStack(spacing: 8) {
                filterPill("All", symbol: nil, on: kindFilter == nil) { kindFilter = nil }
                ForEach(Self.filterKinds, id: \.self) { kind in
                    filterPill(Self.filterName(kind), symbol: nil, on: kindFilter == kind) {
                        kindFilter = kindFilter == kind ? nil : kind
                    }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func filterPill(_ title: String, symbol: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).font(.system(size: 12, weight: .heavy)) }
                Text(title).font(.system(size: 14, weight: .heavy))
            }
            .foregroundStyle(on ? Color.onAction : Color.onBand)
            .padding(.horizontal, 15).frame(height: 32)
            .background(Capsule().fill(on ? Color.action : Color.onBand.opacity(0.12)))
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

    private var bottomBar: some View {
        HStack {
            Spacer()
            // Our own button, in the logo's type. Unlike the system Paste button,
            // iOS asks "Allow Paste?" unless Settings > Pluck > Paste from Other
            // Apps is set to Allow.
            Button {
                let board = UIPasteboard.general
                guard board.hasStrings || board.hasImages || board.hasURLs else {
                    show("Nothing to add. Copy something first.")
                    return
                }
                store.add(pasted: board.itemProviders)
                show("Saved to Pluck")
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.system(size: 17, weight: .black))
                    Text("Add to Pluck").font(.system(size: 19, weight: .black)).tracking(-0.8)
                }
                .foregroundStyle(Color.onAction)
                .padding(.horizontal, 26)
                .frame(height: 56)
                .background(Capsule().fill(Color.action))
            }
            .buttonStyle(.plain)
            .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
            Spacer()
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(alignment: .bottom) {
            LinearGradient(colors: [Color.flat.opacity(0), Color.flat], startPoint: .top, endPoint: .center)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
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

/// The header pill while sync is on: green when up to date, like the Mac's "Active".
struct SyncPill: View {
    @ObservedObject var sync: CloudSync

    var body: some View {
        switch sync.status {
        case .upToDate: BandPill(text: "Synced", dot: .green)
        case .syncing, .starting, .off: BandPill(text: "Syncing", dot: .blue)
        case .noAccount: BandPill(text: "Sign in to iCloud", dot: .orange)
        case .waitingForKey, .keyMismatch: BandPill(text: "Waiting for key", dot: .orange)
        case .failed: BandPill(text: "Sync paused", dot: .orange)
        case .unavailable: BandPill(text: "On this device only", dot: Color(white: 0.6))
        }
    }
}

/// Status on the header block: a dot and a word on an ink (charcoal) pill.
struct BandPill: View {
    let text: String
    let dot: Color
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(dot).frame(width: 7, height: 7)
            Text(text).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 10).frame(height: 26)
        .background(Capsule().fill(Color.bandChip))
        .fixedSize()
    }
}

struct SearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    var fill: Color = Color.primary.opacity(0.06)

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search copies", text: $text)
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
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
    }
}

/// Highlights a row while it's pressed, like a hovered row on the Mac.
/// Each copy is a card with a fine border; the one on the clipboard is solid
/// Pluck yellow, like a highlighter.
private struct RowButtonStyle: ButtonStyle {
    let onClipboard: Bool
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        configuration.label
            .background(shape.fill(onClipboard ? Color.pluckYellow : Color.flat))
            .overlay(shape.fill(Color.primary.opacity(configuration.isPressed ? 0.07 : 0)))
            .overlay(shape.strokeBorder(Color.primary.opacity(onClipboard ? 0 : 0.14), lineWidth: 1))
            .contentShape(.contextMenuPreview, shape)
    }
}

struct ClipRow: View {
    @ObservedObject var store: PhoneStore
    let entry: ClipEntry
    let onClipboard: Bool
    @State private var thumbnail: UIImage?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            KindTile(kind: entry.kind, size: 30, inverted: onClipboard)
            VStack(alignment: .leading, spacing: 5) {
                if let image = entry.image {
                    imagePreview(image)
                } else {
                    titleText
                        .font(.system(size: 16))
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                }
                HStack(spacing: 6) {
                    if onClipboard { YellowTag(text: "NOW", inverted: true) }
                    Text(entry.meta)
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            if entry.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                    .padding(.top, 3)
                    .accessibilityLabel("Pinned")
            }
        }
        .accessibilityValue(onClipboard ? "On the clipboard" : "")
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
    }

    /// Links show their host, with the rest of the address dimmed.
    private var titleText: Text {
        if let link = entry.linkParts {
            return Text(link.host) + Text(link.rest).foregroundColor(.secondary)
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
