import SwiftUI
import PluckCore
import PluckSync

/// The menu bar panel: search, pinned and recent copies, and quick controls.
struct HistoryView: View {
    @ObservedObject var model: HistoryPanelModel
    @ObservedObject private var store: PluckStore
    @FocusState private var searchFocused: Bool
    @AppStorage(Pref.syncEnabled) private var syncOn = false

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
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: model.openCount) { _, _ in searchFocused = true }
        .onAppear { searchFocused = true }
    }

    // MARK: Top

    private var topBar: some View {
        HStack(spacing: 10) {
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
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))

            Toggle("", isOn: Binding(get: { store.enabled }, set: { store.setEnabled($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(Color.pluckYellow)
                .help(store.enabled ? "Turn Pluck off everywhere" : "Turn Pluck on")
        }
        .padding(12)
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
        }
    }

    private func bannerRow(icon: String?, color: Color, text: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            if let icon { Image(systemName: icon).foregroundStyle(color) }
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary)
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
                LazyVStack(alignment: .leading, spacing: 2) {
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
                .padding(.horizontal, 8)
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
            Text(model.query.isEmpty ? "Nothing copied yet" : "No copies match “\(model.query)”")
                .font(.system(size: 13, weight: .medium))
            if model.query.isEmpty {
                Text("Select some text in any app and it shows up here.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 90)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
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
                onChoose: { model.onChoose(entry) },
                onPin: { model.togglePin(entry) },
                onRemove: { model.remove(entry) })
            .id(entry.id)
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 6) {
            if let app = store.targetApp, let id = app.bundleIdentifier {
                let excluded = store.exclusions.isExcluded(id)
                Button { store.toggleExclusion(id) } label: {
                    HStack(spacing: 6) {
                        if let icon = app.icon {
                            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                        }
                        Text(excluded ? "Off in \(app.localizedName ?? id)" : "Disable in \(app.localizedName ?? id)")
                            .lineLimit(1)
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Capsule().fill(excluded ? Color.orange.opacity(0.18) : Color.primary.opacity(0.06)))
                    .foregroundStyle(excluded ? Color.orange : Color.primary)
                }
                .buttonStyle(.plain)
                .disabled(!store.enabled)
                .help(excluded ? "Pluck is disabled in this app. Click to turn it back on."
                               : "Never copy on select in this app")
            }
            Spacer()
            if let sync = store.sync, syncOn {
                SyncStatusPill(sync: sync, action: model.onOpenSyncSettings)
            }
            footerIcon("info.circle", help: "About Pluck", action: model.onOpenAbout)
            footerIcon("gearshape", help: "Settings (⌘,)", action: model.onOpenSettings)
            footerIcon("power", help: "Quit Pluck") { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func footerIcon(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .help(help)
    }
}

// MARK: - Row

struct ClipRow: View {
    let entry: ClipEntry
    let store: PluckStore
    let number: Int?
    let selected: Bool
    let onClipboard: Bool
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
        if let url = appURL {
            let name = FileManager.default.displayName(atPath: url.path)
            parts.append(name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
        }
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

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                appIcon
                VStack(alignment: .leading, spacing: 3) {
                    if let image = entry.image {
                        imagePreview(image)
                    } else {
                        Text(title)
                            .font(.system(size: 13))
                            .lineLimit(selected ? 6 : 2)
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 5) {
                        if onClipboard {
                            Circle().fill(Color.pluckYellow).frame(width: 7, height: 7)
                            Text("On clipboard ·").fontWeight(.medium)
                        }
                        Text(meta)
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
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
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(selected ? Color.primary.opacity(0.08) : Color.clear)
        )
        .onHover { hovering = $0 }
        .help(entry.image.map { "Image, \($0.dimensions)" }
              ?? entry.files.map { ClipboardHistory.filesTooltip(for: $0) }
              ?? ClipboardHistory.tooltip(for: entry.text))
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
        let maxHeight: CGFloat = selected ? 150 : 64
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

    /// The first file's icon for a file copy; otherwise the app it was copied in.
    private var appIcon: some View {
        Group {
            if let file = entry.files?.first {
                Image(nsImage: NSWorkspace.shared.icon(forFile: file)).resizable()
            } else if let url = appURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
            } else {
                Image(systemName: "doc.on.clipboard")
                    .resizable().scaledToFit()
                    .padding(3)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 22, height: 22)
        .padding(.top, 1)
    }

    /// Always the same width: buttons fade in on hover rather than being added,
    /// so text never rewraps (and rows never jump) as the mouse moves.
    private var trailing: some View {
        let showActions = hovering || selected
        return HStack(spacing: 2) {
            rowButton(entry.pinned ? "pin.slash" : "pin", help: entry.pinned ? "Unpin" : "Pin", action: onPin)
                .opacity(entry.pinned || showActions ? 1 : 0)
                .allowsHitTesting(entry.pinned || showActions)
            rowButton("trash", help: "Delete", tint: .red, action: onRemove)
                .opacity(showActions ? 1 : 0)
                .allowsHitTesting(showActions)
            Text(number.map { $0 <= 9 ? "⌘\($0)" : "" } ?? "")
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 26, alignment: .trailing)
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
                Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(color)
                Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8).frame(height: 24)
            .background(Capsule().fill(color.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .help("iCloud sync. Click for its settings.")
    }

    private var look: (String, String, Color) {
        switch sync.status {
        case .upToDate: ("checkmark.icloud.fill", "Synced", .green)
        case .syncing, .starting, .off: ("arrow.triangle.2.circlepath.icloud", "Syncing", .blue)
        case .noAccount: ("exclamationmark.icloud", "Sign in to iCloud", .orange)
        case .waitingForKey, .keyMismatch: ("key.icloud", "Needs key", .orange)
        case .failed: ("exclamationmark.icloud", "Sync paused", .orange)
        case .unavailable: ("icloud.slash", "No iCloud", .secondary)
        }
    }
}
