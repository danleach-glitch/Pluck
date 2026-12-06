import SwiftUI
import PluckCore
import PluckSync

/// The menu bar panel: search, pinned and recent copies, and quick controls.
struct HistoryView: View {
    @ObservedObject var model: HistoryPanelModel
    @ObservedObject private var store: PluckStore
    @FocusState private var searchFocused: Bool
    @AppStorage(Pref.syncEnabled) private var syncOn = false
    @AppStorage("panelTipSeen") private var tipSeen = false

    init(model: HistoryPanelModel) {
        self.model = model
        _store = ObservedObject(wrappedValue: model.store)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            banner
            list
            Divider().opacity(0.6)
            footer
        }
        .frame(width: HistoryPanelController.size.width, height: HistoryPanelController.size.height)
        .background(Color.flat)
        .onChange(of: model.openCount) { _, _ in searchFocused = true }
        .onAppear { searchFocused = true }
    }

    // MARK: Top

    /// The bold header from the website: a yellow strip (black at night) with the
    /// wordmark and sync status, then search.
    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Wordmark(size: 24)
                Spacer()
                if let sync = store.sync, syncOn {
                    SyncStatusPill(sync: sync, action: model.onOpenSyncSettings)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(Color.band)
            searchField.padding(.horizontal, 14).padding(.top, 12)
            kindFilters.padding(.horizontal, 14).padding(.top, 10).padding(.bottom, 10)
            Divider().opacity(0.6)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Search copies", text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searchFocused)
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
    }

    @ViewBuilder private var banner: some View {
        if !store.enabled {
            bannerRow(icon: nil, color: .secondary, text: "Pluck is off. Nothing is copied or saved.",
                      action: "Turn On") { store.setEnabled(true) }
        } else if !store.accessibilityAllowed {
            bannerRow(icon: "exclamationmark.triangle.fill", color: .orange,
                      text: "Copy on select needs Accessibility access.", action: "Allow…") {
                AccessibilityAccess.request()
            }
        } else if !tipSeen {
            bannerRow(icon: "lightbulb.fill", color: Color.pluckYellow,
                      text: "Select text in any app and it’s saved here. Click a copy, or press Return, to copy it again.",
                      action: "Got It") { tipSeen = true }
        }
    }

    private func bannerRow(icon: String?, color: Color, text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            if let icon { Image(systemName: icon).foregroundStyle(color) }
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action, action: perform)
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.pluckYellow))
                .foregroundStyle(Color.pluckInk)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.opacity(0.1)))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: List

    private static let topID = "top"

    private var list: some View {
        let pinned = model.pinned
        let recent = model.recent
        let order = pinned + recent
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    Color.clear.frame(height: 0).id(Self.topID)
                    if order.isEmpty {
                        emptyState
                    }
                    if !pinned.isEmpty {
                        sectionLabel("Pinned")
                        ForEach(pinned) { row($0, number: order.firstIndex(of: $0)) }
                    }
                    if !recent.isEmpty {
                        if !pinned.isEmpty { sectionLabel("Recent") }
                        ForEach(recent) { row($0, number: order.firstIndex(of: $0)) }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)
            }
            .onChange(of: model.selectedID) { _, id in
                guard let id else { return }
                withAnimation(.easeOut(duration: 0.1)) { proxy.scrollTo(id) }
            }
            .onChange(of: model.scrollToTopCount) { _, _ in
                // After the selection's own scroll, so the top wins.
                DispatchQueue.main.async {
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(Self.topID, anchor: .top) }
                }
            }
            .onChange(of: model.openCount) { _, _ in
                proxy.scrollTo(Self.topID, anchor: .top)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: model.query.isEmpty ? "text.cursor" : "magnifyingglass")
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(.tertiary)
            Text(!model.query.isEmpty ? "No copies match “\(model.query)”"
                 : model.kind.map { "No \(Self.filterName($0).lowercased()) yet" } ?? "Nothing copied yet")
                .font(.system(size: 13, weight: .medium))
            if model.query.isEmpty, model.kind == nil {
                Text("Select some text in any app and it shows up here.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    // MARK: Type filters

    static func filterName(_ kind: ClipKind) -> String {
        switch kind {
        case .text: "Text"
        case .link: "Links"
        case .image: "Images"
        case .files: "Files"
        }
    }

    /// All, Text, Links, Images, Files, as on iPhone.
    private var kindFilters: some View {
        HStack(spacing: 6) {
            filterPill("All", on: model.kind == nil) { model.kind = nil }
            ForEach([ClipKind.text, .link, .image, .files], id: \.self) { kind in
                filterPill(Self.filterName(kind), on: model.kind == kind) {
                    model.kind = model.kind == kind ? nil : kind
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func filterPill(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .heavy))
                .foregroundStyle(on ? Color.onAction : Color.secondary)
                .padding(.horizontal, 10).frame(height: 22)
                .background(Capsule().fill(on ? Color.action : Color.primary.opacity(0.07)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func sectionLabel(_ text: String) -> some View {
        SectionTag(text: text)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }

    private func row(_ entry: ClipEntry, number: Int?) -> some View {
        ClipRow(entry: entry,
                store: store,
                number: number.map { $0 + 1 },
                selected: model.keyboardActive && model.selectedID == entry.id,
                onClipboard: model.isOnClipboard(entry),
                showNumber: model.commandHeld,
                onChoose: { model.onChoose(entry) },
                onPin: { model.togglePin(entry) },
                onRemove: { model.remove(entry) })
            .id(entry.id)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                hint("↩", "Copy")
                hint("⌘1–9", "Quick copy")
                hint("⌘P", "Pin")
            }
            Spacer(minLength: 8)
            moreMenu
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold))
                .padding(.horizontal, 4).padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.secondary.opacity(0.45)))
            Text(label).font(.system(size: 11.5))
        }
        .foregroundStyle(.secondary)
        .fixedSize()
    }

    /// Pause, per-app exclusion, Settings, About and Quit, in one place.
    private var moreMenu: some View {
        Menu {
            Button(store.enabled ? "Pause Pluck" : "Resume Pluck") { store.setEnabled(!store.enabled) }
            if let app = store.targetApp, let id = app.bundleIdentifier {
                Toggle("Don’t Save from \(app.localizedName ?? id)", isOn: Binding(
                    get: { store.exclusions.isExcluded(id) },
                    set: { _ in store.toggleExclusion(id) }))
            }
            Divider()
            Button("Settings…", action: model.onOpenSettings).keyboardShortcut(",")
            Button("About Pluck", action: model.onOpenAbout)
            Divider()
            Button("Quit Pluck") { NSApp.terminate(nil) }.keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 26)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("More")
    }
}

// MARK: - Row

struct ClipRow: View {
    let entry: ClipEntry
    let store: PluckStore
    let number: Int?
    let selected: Bool
    let onClipboard: Bool
    var showNumber = false
    let onChoose: () -> Void
    let onPin: () -> Void
    let onRemove: () -> Void

    @State private var hovering = false
    @State private var thumbnail: NSImage?

    private var appURL: URL? {
        entry.appBundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    }

    private var meta: String {
        var parts: [String] = []
        if let appName { parts.append(appName) }
        parts.append(Self.relative.localizedString(for: entry.date, relativeTo: Date()))
        if let image = entry.image {
            parts.insert("Image \(image.dimensions)", at: 0)
        } else if let files = entry.files, !files.isEmpty {
            parts.append(files.count == 1 ? "File" : "\(files.count) files")
        } else if entry.text.count > 140 {
            parts.append("\(entry.text.count.formatted()) characters")
        }
        return parts.joined(separator: " · ")
    }

    private var appName: String? {
        guard let url = appURL else { return nil }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                kindIcon
                VStack(alignment: .leading, spacing: 3) {
                    if let image = entry.image {
                        imagePreview(image)
                    } else {
                        titleText
                            .font(.system(size: 13, weight: selected ? .semibold : .regular))
                            .lineLimit(selected ? 6 : 1)
                            .truncationMode(.tail)
                            .foregroundStyle(selected ? Color.pluckInk : Color.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 5) {
                        if onClipboard { OnClipboardTag(inverted: selected) }
                        Text(meta)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(selected ? Color.pluckInk.opacity(0.65) : Color.secondary)
                    .lineLimit(1)
                    if accessDenied {
                        Button { NSWorkspace.shared.open(FileAccess.settingsURL) } label: {
                            Label("Pluck can't paste this file. Allow access…", systemImage: "lock.fill")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.plain)
                        .help("Opens Files & Folders in System Settings. Turn on the folder for Pluck.")
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onChoose)
            trailing
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        // Each copy is a card with a fine border; the selected one is solid
        // yellow, like a highlighter (the website's look).
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(selected ? Color.pluckYellow : hovering ? Color.primary.opacity(0.05) : Color.flat)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(selected ? 0 : 0.13), lineWidth: 1)
        )
        .onHover { hovering = $0 }
        .help((onClipboard ? "On the clipboard now\n" : "")
              + (entry.image.map { "Image, \($0.dimensions)" }
                 ?? entry.files.map { ClipboardHistory.filesTooltip(for: $0) }
                 ?? ClipboardHistory.tooltip(for: entry.text)))
        .accessibilityValue(onClipboard ? "On the clipboard" : "")
    }

    /// Links show their host, with the rest of the address dimmed.
    private var titleText: Text {
        if !selected, let link = entry.linkParts {
            return Text(link.host) + Text(link.rest).foregroundColor(.secondary)
        }
        return Text(title)
    }

    /// macOS refused Pluck access to one of this copy's files.
    private var accessDenied: Bool {
        (entry.files ?? []).contains(where: store.deniedFiles.contains)
    }

    private var title: String {
        if let files = entry.files, !files.isEmpty {
            // Selected: the file names, one per line (up to the row's six lines).
            return selected ? entry.text : ClipboardHistory.filesTitle(for: files)
        }
        return selected ? String(entry.text.prefix(600)) : ClipboardHistory.menuTitle(for: entry.text, maxLength: 160)
    }

    /// The image, scaled to fit a short row (taller when selected), with a hairline border
    /// so white screenshots don't vanish into the panel.
    private func imagePreview(_ image: ClipImage) -> some View {
        let maxHeight: CGFloat = selected ? 150 : 44
        return Group {
            if let thumb = thumbnail ?? store.cachedThumbnail(image) {
                Image(nsImage: thumb)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: min(maxHeight, CGFloat(image.height)))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
            } else {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .overlay(Image(systemName: "photo").foregroundStyle(.tertiary))
                    .frame(width: 64, height: 44)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: image.hash) { thumbnail = await store.thumbnail(image) }
    }

    /// What the copy is: a yellow tile (ink on the yellow selected row).
    private var kindIcon: some View {
        KindTile(kind: entry.kind, size: 20, inverted: selected)
    }

    /// Always the same width: buttons fade in on hover rather than being added,
    /// so text never rewraps (and rows never jump) as the mouse moves.
    private var trailing: some View {
        let showActions = hovering || selected
        return HStack(spacing: 2) {
            ZStack {
                // Pinned shows as a filled yellow pin; hovering turns it into Unpin.
                if entry.pinned && !showActions {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.pluckYellow)
                        .frame(width: 24, height: 22)
                        .accessibilityLabel("Pinned")
                }
                rowButton(entry.pinned ? "pin.slash" : "pin", help: entry.pinned ? "Unpin (⌘P)" : "Pin (⌘P)", action: onPin)
                    .opacity(showActions ? 1 : 0)
                    .allowsHitTesting(showActions)
            }
            rowButton("trash", help: "Delete (⌘⌫)", tint: .red, action: onRemove)
                .opacity(showActions ? 1 : 0)
                .allowsHitTesting(showActions)
            Text(showNumber ? number.map { $0 <= 9 ? "⌘\($0)" : "" } ?? "" : "")
                .font(.system(size: 11, weight: .bold).monospacedDigit())
                .foregroundStyle(selected ? Color.pluckInk : Color.secondary)
                .frame(width: showNumber ? 26 : 0, alignment: .trailing)
        }
        .padding(.top, 1)
    }

    private func rowButton(_ symbol: String, help: String, tint: Color = .secondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .help(help)
    }
}

/// Plain button that shows a soft background on hover and press.
struct HoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoverBackground(pressed: configuration.isPressed) { configuration.label }
    }
}

private struct HoverBackground<Content: View>: View {
    let pressed: Bool
    @ViewBuilder let content: () -> Content
    @State private var hovering = false

    var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(pressed ? 0.14 : hovering ? 0.08 : 0))
            )
            .onHover { hovering = $0 }
    }
}

/// iCloud sync at a glance in the panel's footer; click for the iCloud Sync tab.
private struct SyncStatusPill: View {
    @ObservedObject var sync: CloudSync
    let action: () -> Void

    var body: some View {
        let (symbol, text, color) = look
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(color)
                Text(text).font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white)
            }
            .padding(.horizontal, 10).frame(height: 24)
            .background(Capsule().fill(Color.bandChip))
        }
        .buttonStyle(.plain)
        .help("iCloud sync. Click for its settings.")
    }

    private var look: (String, String, Color) {
        switch sync.status {
        case .upToDate: ("checkmark.icloud.fill", "Synced", .green)
        case .syncing, .starting, .off: ("arrow.triangle.2.circlepath.icloud", "Syncing", .blue)
        case .noAccount: ("exclamationmark.icloud", "Sign in to iCloud", .orange)
        case .waitingForKey, .keyMismatch: ("key.icloud", "Waiting for key", .orange)
        case .failed: ("exclamationmark.icloud", "Sync paused", .orange)
        case .unavailable: ("icloud.slash", "On this Mac only", .secondary)
        }
    }
}

/// "ON CLIPBOARD" in a small solid tag; ink when the row itself is yellow.
private struct OnClipboardTag: View {
    var inverted = false
    var body: some View {
        Text("ON CLIPBOARD")
            .font(.system(size: 8.5, weight: .black))
            .tracking(0.6)
            .foregroundStyle(inverted ? Color.pluckYellow : Color.pluckInk)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(inverted ? Color.pluckInk : Color.pluckYellow))
    }
}
