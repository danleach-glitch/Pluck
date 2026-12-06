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
}

struct SettingsView: View {
    let clearHistory: () -> Void
    let close: () -> Void

    static let size = NSSize(width: 500, height: 600)

    enum Tab: Hashable { case general, excluded }

    @AppStorage(Pref.enabled) private var enabled = true
    @AppStorage(Pref.autoCopy) private var autoCopy = true
    @AppStorage(Pref.fallback) private var fallback = true
    @AppStorage(Pref.historyLimit) private var historyLimit = 25
    @State private var tab: Tab

    init(clearHistory: @escaping () -> Void, close: @escaping () -> Void = {}, tab: Tab = .general) {
        self.clearHistory = clearHistory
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

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            Picker("", selection: $tab) {
                Text("General").tag(Tab.general)
                Text(visibleExcluded.isEmpty ? "Excluded Apps" : "Excluded Apps (\(visibleExcluded.count))").tag(Tab.excluded)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(maxWidth: .infinity)

            switch tab {
            case .general: generalTab
            case .excluded: excludedTab
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
        .padding(.bottom, 24)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .topTrailing) { closeButton }
        .onAppear(perform: refresh)
        .onReceive(tick) { _ in refresh() }
        .confirmationDialog("Clear all saved copies?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { clearHistory(); refresh() }
        } message: {
            Text("This can't be undone. What's on the clipboard now stays there.")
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
        .padding(12)
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable().frame(width: 56, height: 56)
                .saturation(enabled ? 1 : 0)
            VStack(alignment: .leading, spacing: 4) {
                Text("Pluck").font(.system(size: 22, weight: .bold))
                statusPill
            }
            Spacer()
            Toggle("", isOn: $enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.large)
                .help(enabled ? "Turn Pluck off everywhere" : "Turn Pluck on")
        }
    }

    @ViewBuilder private var statusPill: some View {
        if !enabled {
            pill("Off", color: .secondary, systemImage: "power")
        } else if !accessibilityAllowed {
            Button {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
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
            }

            group("History") {
                SettingRow(symbol: "clock.arrow.circlepath", tint: .blue, title: "Remember") {
                    Picker("", selection: $historyLimit) {
                        ForEach(Pref.historyLimitChoices, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .labelsHidden().pickerStyle(.segmented).frame(width: 180)
                }
                SettingRow(symbol: "trash", tint: .red, title: "Clear history",
                           caption: savedCount == 1 ? "1 copy saved" : "\(savedCount) copies saved") {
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

            HStack(spacing: 8) {
                TextField("Search", text: $search)
                    .textFieldStyle(.roundedBorder)
                addMenu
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
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07)))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var addMenu: some View {
        Menu {
            let running = runningAppsToOffer
            if !running.isEmpty {
                Section("Open Apps") {
                    ForEach(running, id: \.id) { app in
                        Button { setExcluded(excluded + [app.id]) } label: {
                            Label { Text(app.name) } icon: { Image(nsImage: app.icon) }
                        }
                    }
                }
            }
            Button("Choose from Applications…", action: chooseApps)
        } label: {
            Label("Add", systemImage: "plus")
        }
        .fixedSize()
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

    private var runningAppsToOffer: [AppInfo] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> AppInfo? in
                guard let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                      !excluded.contains(id) else { return nil }
                let icon = app.icon ?? NSImage()
                icon.size = NSSize(width: 16, height: 16)
                return AppInfo(id: id, name: app.localizedName ?? id, icon: icon)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: Layout

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                _VariadicView.Tree(DividedLayout()) { content() }
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07)))
        }
    }

    // MARK: Actions

    private func refresh() {
        accessibilityAllowed = AXIsProcessTrusted()
        savedCount = UserDefaults.standard.stringArray(forKey: Pref.history)?.count ?? 0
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
                    .foregroundStyle(.secondary)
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
