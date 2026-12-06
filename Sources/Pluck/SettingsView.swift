import SwiftUI
import Combine
import ServiceManagement
import ApplicationServices
import UniformTypeIdentifiers
import PluckCore

/// Highlighter yellow and ink, shared with the app icon.
extension Color {
    static let pluckYellow = Color(red: 1, green: 0.847, blue: 0.29)
    static let pluckInk = Color(red: 0.106, green: 0.11, blue: 0.133)
    /// A raised surface: white in light mode, a lighter grey than the window in dark mode.
    static let raised = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(white: 1, alpha: 0.14) : .white
    })

    // The bold look (from the website): yellow blocks by day, black by night.
    private static func dynamic(_ light: NSColor, _ dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light })
    }
    private static let yellowNS = NSColor(red: 1, green: 0.847, blue: 0.29, alpha: 1)
    private static let inkNS = NSColor(red: 0.106, green: 0.11, blue: 0.133, alpha: 1)
    private static let charcoalNS = NSColor(red: 0.165, green: 0.169, blue: 0.192, alpha: 1)
    static let charcoal = Color(nsColor: charcoalNS)
    /// Header and poster blocks: yellow in light mode, black in dark mode.
    static let band = dynamic(yellowNS, nightNS)
    /// Text on `band`: ink on yellow, yellow on black.
    static let onBand = dynamic(inkNS, yellowNS)
    /// Pills on `band`: ink on yellow, charcoal on black.
    static let bandChip = dynamic(inkNS, charcoalNS)
    /// Main buttons: ink with yellow text by day, yellow with ink text by night.
    static let action = dynamic(inkNS, yellowNS)
    static let onAction = dynamic(yellowNS, inkNS)
    /// Flat surfaces (panel, Settings): white by day, black by night, no grey cards.
    static let flat = dynamic(.white, nightNS)
    /// Night: a soft near-black (pure black was too harsh).
    private static let nightNS = NSColor(red: 0.075, green: 0.078, blue: 0.094, alpha: 1)
}

/// What a copy is (text, link, image, files) as a yellow tile with an ink
/// symbol; inverted (ink tile, yellow symbol) on a yellow row.
struct KindTile: View {
    let kind: ClipKind
    var size: CGFloat = 22
    var inverted = false

    static func symbol(for kind: ClipKind) -> String {
        switch kind {
        case .text: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .files: "doc"
        }
    }

    var body: some View {
        Image(systemName: Self.symbol(for: kind))
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(inverted ? Color.pluckYellow : Color.pluckInk)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(inverted ? Color.pluckInk : Color.pluckYellow))
            .accessibilityHidden(true)
    }
}

/// "Pluck" set like the website: Black weight, tight tracking.
struct Wordmark: View {
    var size: CGFloat = 24
    var color: Color = .onBand
    var body: some View {
        Text("Pluck")
            .font(.system(size: size, weight: .black))
            .tracking(-size * 0.05)
            .foregroundStyle(color)
    }
}

/// Small uppercase section labels, like the website's tags.
struct SectionTag: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .heavy))
            .tracking(1.4)
            .foregroundStyle(.secondary)
    }
}

struct SettingsView: View {
    @ObservedObject var store: PluckStore
    let close: () -> Void
    var updates: Updates?

    #if Sparkle
    static let size = NSSize(width: 580, height: 750)
    #else
    static let size = NSSize(width: 580, height: 690)  // no update row
    #endif

    enum Tab: Hashable { case general, excluded, sync }
    /// Posted with a `Tab` to switch the open Settings window to it.
    static let showTab = Notification.Name("PluckSettingsShowTab")

    @AppStorage(Pref.enabled) private var enabled = true
    @AppStorage(Pref.autoCopy) private var autoCopy = true
    @AppStorage(Pref.fallback) private var fallback = true
    @AppStorage(Pref.saveFiles) private var saveFiles = true
    @AppStorage(Pref.historyLimit) private var historyLimit = 25
    @AppStorage(Pref.autoDeleteHours) private var autoDeleteHours = 0
    @State private var tab: Tab

    init(store: PluckStore, updates: Updates? = nil, close: @escaping () -> Void = {}, tab: Tab = .general) {
        self.store = store
        self.updates = updates
        self.close = close
        _tab = State(initialValue: tab)
    }
    @State private var excluded: [String] = UserDefaults.standard.stringArray(forKey: Pref.excludedApps) ?? []
    @State private var search = ""
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var accessibilityAllowed = AXIsProcessTrusted()
    @State private var savedCount = 0
    @State private var confirmClear = false
    @State private var showPicker = false
    @AppStorage(Pref.syncEnabled) private var syncOn = false

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // An ink block with the title and tabs, like the website's dark bands.
            VStack(alignment: .leading, spacing: 18) {
                header
                tabBar
                    .onReceive(NotificationCenter.default.publisher(for: Self.showTab)) { note in
                        if let t = note.object as? Tab { tab = t }
                    }
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            .padding(.bottom, 18)
            // Yellow by day, black by night, like iPhone's Settings.
            .background(Color.band)

            VStack(alignment: .leading, spacing: 18) {
                switch tab {
                case .general: generalTab
                case .excluded: excludedTab
                case .sync:
                    if let sync = store.sync { SyncSettingsView(store: store, sync: sync) }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 24)
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background(Color.flat)
        // Drag anywhere that isn't a control to move the window.
        .gesture(WindowDragGesture())
        .onAppear(perform: refresh)
        .onReceive(tick) { _ in refresh() }
        .overlay {
            if confirmClear { clearConfirmation }
        }
    }

    /// Our own confirmation card: the system dialog's red-on-dark-red button is hard to read.
    private var clearConfirmation: some View {
        ZStack {
            Color.black.opacity(0.55)
                .onTapGesture { confirmClear = false }
            VStack(alignment: .leading, spacing: 8) {
                Text("Clear all saved copies?")
                    .font(.system(size: 16, weight: .bold))
                Text("Pinned copies are kept. This can't be undone.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button { confirmClear = false } label: {
                        Text("Cancel")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.1)))
                            .contentShape(Rectangle())
                    }
                    .keyboardShortcut(.cancelAction)
                    Button {
                        store.clearUnpinned(); refresh(); confirmClear = false
                    } label: {
                        Text("Clear History")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(red: 0.86, green: 0.2, blue: 0.18)))
                            .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
            .padding(22)
            .frame(width: 320)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(nsColor: NSColor(name: nil) { a in
                a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.19, alpha: 1) : .white
            })))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
        }
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .keyboardShortcut("w", modifiers: .command)
        .help("Close (⌘W)")
    }

    // MARK: Tabs

    private var tabBar: some View {
        HStack(spacing: 6) {
            tabButton(.general, title: "General", symbol: "slider.horizontal.3", count: nil)
            tabButton(.excluded, title: "Excluded Apps", symbol: "hand.raised", count: visibleExcluded.count)
            if store.sync != nil {
                tabButton(.sync, title: syncOn ? "iCloud Sync (On)" : "iCloud Sync", symbol: "icloud", count: nil)
            }
        }
    }

    private func tabButton(_ value: Tab, title: String, symbol: String, count: Int?) -> some View {
        let selected = tab == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { tab = value }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(selected ? Color.onAction : Color.onBand.opacity(0.14)))
                        .foregroundStyle(selected ? Color.action : Color.onBand)
                }
            }
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(selected ? Color.onAction : Color.onBand)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(Capsule().fill(selected ? Color.action : Color.onBand.opacity(0.12)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 56, height: 56)
                .saturation(enabled ? 1 : 0)
            VStack(alignment: .leading, spacing: 6) {
                Text("Settings")
                    .font(.system(size: 34, weight: .black))
                    .tracking(-1.6)
                    .foregroundStyle(Color.onBand)
                statusPill
            }
            Spacer()
            Toggle("", isOn: $enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.large)
                .help(enabled ? "Turn Pluck off everywhere" : "Turn Pluck on")
            Divider().frame(height: 24).padding(.horizontal, 4)
            closeButton
        }
    }

    @ViewBuilder private var statusPill: some View {
        if !enabled {
            pill("Off", color: .secondary, systemImage: "power")
        } else if !accessibilityAllowed {
            Button {
                AccessibilityAccess.request()
            } label: {
                pill("Needs Accessibility access", color: .orange, systemImage: "exclamationmark.triangle.fill")
            }
            .buttonStyle(.plain)
            .help("Pluck needs Accessibility access to read selected text. Click to open System Settings.")
        } else if autoCopy {
            pill("Active", color: .green, systemImage: "circle.fill")
        } else {
            pill("Recording ⌘C copies only", color: .blue, systemImage: "circle.fill")
        }
    }

    private func pill(_ text: String, color: Color, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .labelStyle(PillLabelStyle(color: color))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.14)))
    }

    // MARK: General tab

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 18) {
            group("Copying") {
                SettingRow(symbol: "text.cursor", tint: .pluckYellow, glyph: .pluckInk,
                           title: "Copy when you select text",
                           caption: "Drag, double-click or triple-click and it's copied.") {
                    Toggle("", isOn: $autoCopy).labelsHidden().toggleStyle(.switch)
                }
                SettingRow(symbol: "command", tint: .indigo,
                           title: "Press ⌘C in other apps",
                           caption: "For apps that don't share selected text with macOS.") {
                    Toggle("", isOn: $fallback).labelsHidden().toggleStyle(.switch)
                }
                .disabled(!autoCopy)
                .opacity(autoCopy ? 1 : 0.5)
                SettingRow(symbol: "doc.on.doc", tint: .teal,
                           title: "Save copied files",
                           caption: "macOS asks once per folder, such as Downloads, so Pluck can paste them back.") {
                    Toggle("", isOn: $saveFiles).labelsHidden().toggleStyle(.switch)
                }
            }

            group("History") {
                SettingRow(symbol: "clock.arrow.circlepath", tint: .blue, title: "Remember") {
                    Picker("", selection: $historyLimit) {
                        ForEach(Pref.historyLimitChoices, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 180)
                }
                SettingRow(symbol: "timer", tint: .orange, title: "Delete copies",
                           caption: "Pinned copies are kept.") {
                    Picker("", selection: $autoDeleteHours) {
                        ForEach(Pref.autoDeleteChoices, id: \.hours) { Text($0.label).tag($0.hours) }
                    }
                    .labelsHidden().fixedSize()
                }
                SettingRow(symbol: "trash", tint: .red, title: "Clear history",
                           caption: (savedCount == 1 ? "1 copy" : "\(savedCount) copies") + " saved, encrypted on this Mac") {
                    Button("Clear…") { confirmClear = true }
                        .disabled(savedCount == 0)
                }
            }

            group("General") {
                SettingRow(symbol: "power", tint: .green, title: "Open at login",
                           caption: loginError) {
                    Toggle("", isOn: $openAtLogin).labelsHidden().toggleStyle(.switch)
                        .onChange(of: openAtLogin) { _, on in setOpenAtLogin(on) }
                }
                #if Sparkle
                if let updates { UpdatesRow(updates: updates) }
                #endif
            }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.55)
    }

    // MARK: Excluded apps tab

    private var excludedTab: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pluck never copies selected text in these apps.")
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            HStack(spacing: 10) {
                SearchBox(text: $search, prompt: "Search excluded apps")
                addButton
            }

            ScrollView {
                VStack(spacing: 0) {
                    let rows = filteredExcluded
                    if rows.isEmpty {
                        Text(search.isEmpty ? "No apps excluded. Use Add to pick some." : "No excluded apps match “\(search)”.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: 120)
                    }
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, app in
                        ExcludedAppRow(bundleID: app.id) { setExcluded(excluded.filter { $0 != app.id }) }
                        if index < rows.count - 1 { Divider().padding(.leading, 52) }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12)))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var addButton: some View {
        Button { showPicker.toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                Text("Add App").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(Color.pluckInk)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.pluckYellow))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .popover(isPresented: $showPicker, arrowEdge: .bottom) {
            AppPicker(excluded: Set(excluded),
                      toggle: { id in
                          setExcluded(excluded.contains(id) ? excluded.filter { $0 != id } : excluded + [id])
                      },
                      chooseOther: { showPicker = false; chooseApps() },
                      done: { showPicker = false })
        }
    }

    // MARK: Data

    private struct AppInfo { let id: String; let name: String; let icon: NSImage }

    /// Excluded apps to list. Hides the built-in defaults for apps that aren't
    /// installed (they stay excluded, so installing one later is covered).
    private var visibleExcluded: [String] {
        excluded.filter {
            !AppExclusions.defaultBundleIDs.contains($0)
                || NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
        }
    }

    private var filteredExcluded: [AppInfo] {
        visibleExcluded
            .map { id in AppInfo(id: id, name: ExcludedAppRow.displayName(for: id), icon: NSImage()) }
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Layout

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTag(text: title)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                _VariadicView.Tree(DividedLayout()) { content() }
            }
        }
    }

    // MARK: Actions

    private func refresh() {
        accessibilityAllowed = AXIsProcessTrusted()
        savedCount = store.history.recent.count
        excluded = UserDefaults.standard.stringArray(forKey: Pref.excludedApps) ?? []
    }

    private func setExcluded(_ ids: [String]) {
        UserDefaults.standard.set(AppExclusions(bundleIDs: ids).bundleIDs, forKey: Pref.excludedApps)
        refresh()
    }

    private func chooseApps() {
        let panel = NSOpenPanel()
        panel.title = "Choose apps Pluck should never copy from"
        panel.prompt = "Exclude"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        setExcluded(excluded + ids)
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

// MARK: - Rows

struct SettingRow<Trailing: View>: View {
    let symbol: String
    let tint: Color
    var glyph: Color = .white
    let title: String
    var caption: String? = nil
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(glyph)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(tint))
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let caption {
                    Text(caption).font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

struct ExcludedAppRow: View {
    let bundleID: String
    let onRemove: () -> Void

    private var appURL: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) }

    /// The app's name as Finder shows it, or the bundle ID if it isn't installed.
    static func displayName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let url = appURL {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                } else {
                    Image(systemName: "app.dashed").resizable().foregroundStyle(.tertiary)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.displayName(for: bundleID))
                if appURL == nil {
                    Text("Not installed").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white, .red)
            }
            .buttonStyle(.plain)
            .help("Allow copying in this app again")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

/// Puts a hairline between each row of a group, inset past the icon.
private struct DividedLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        ForEach(children) { child in
            child
            if child.id != last {
                Divider().padding(.leading, 52)
            }
        }
    }
}

private struct PillLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 8)).foregroundStyle(color)
            configuration.title
        }
    }
}

/// A 36pt rounded search field with an icon and a clear button.
struct SearchBox: View {
    @Binding var text: String
    let prompt: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focused)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(focused ? Color.accentColor.opacity(0.7) : Color.primary.opacity(0.08), lineWidth: focused ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

#if Sparkle
/// Opt-in update checks. Shown only in the real app (renders pass no updater).
struct UpdatesRow: View {
    @ObservedObject var updates: Updates
    var body: some View {
        SettingRow(symbol: "arrow.triangle.2.circlepath", tint: .blue, title: "Check for updates",
                   caption: "Asks GitHub for new versions. Nothing you copy is sent.") {
            HStack(spacing: 10) {
                Button("Check Now") { updates.checkNow() }
                    .disabled(!updates.canCheck)
                Toggle("", isOn: $updates.automaticChecks).labelsHidden().toggleStyle(.switch)
                    .help("Check automatically")
            }
        }
    }
}
#endif
