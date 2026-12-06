import SwiftUI
import UniformTypeIdentifiers

/// An installed or running app, for the exclusion picker.
struct PickableApp: Identifiable, Hashable {
    let id: String      // bundle ID
    let name: String
    let url: URL
    let isRunning: Bool

    /// Running apps first, then everything in the usual Applications folders.
    static func load() -> [PickableApp] {
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> PickableApp? in
                guard let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                      let url = app.bundleURL else { return nil }
                return PickableApp(id: id, name: app.localizedName ?? id, url: url, isRunning: true)
            }
        let runningIDs = Set(running.map(\.id))

        let fm = FileManager.default
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications",
                       "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        var seen = runningIDs
        var installed: [PickableApp] = []
        for folder in folders {
            let urls = (try? fm.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)) ?? []
            for url in urls where url.pathExtension == "app" {
                guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                      seen.insert(id).inserted else { continue }
                let name = fm.displayName(atPath: url.path)
                installed.append(PickableApp(id: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name,
                                             url: url, isRunning: false))
            }
        }
        let byName: (PickableApp, PickableApp) -> Bool = {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        return running.sorted(by: byName) + installed.sorted(by: byName)
    }
}

/// Popover for choosing apps to exclude. Click a row to exclude or include it.
struct AppPicker: View {
    let excluded: Set<String>
    let toggle: (String) -> Void
    let chooseOther: () -> Void
    let done: () -> Void

    @State private var apps: [PickableApp] = []
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var filtered: [PickableApp] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            SearchBox(text: $query, prompt: "Search apps")
                .focused($searchFocused)
                .padding(12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    let running = filtered.filter(\.isRunning)
                    let installed = filtered.filter { !$0.isRunning }
                    if !running.isEmpty {
                        label("Open now")
                        ForEach(running) { row($0) }
                    }
                    if !installed.isEmpty {
                        label("All apps")
                        ForEach(installed) { row($0) }
                    }
                    if filtered.isEmpty && !apps.isEmpty {
                        Text("No apps match “\(query)”")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }

            Divider()
            HStack {
                Button("Choose Other…", action: chooseOther)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Button(action: done) {
                    Text("Done")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.pluckInk)
                        .padding(.horizontal, 16).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.pluckYellow))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 320, height: 420)
        .onAppear {
            if apps.isEmpty { apps = PickableApp.load() }
            searchFocused = true
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 2)
    }

    private func row(_ app: PickableApp) -> some View {
        let isExcluded = excluded.contains(app.id)
        return Button { toggle(app.id) } label: {
            HStack(spacing: 10) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                    .resizable().frame(width: 26, height: 26)
                Text(app.name)
                    .font(.system(size: 13))
                    .lineLimit(1)
                Spacer()
                if isExcluded {
                    Text("Excluded")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(Color.pluckYellow))
                        .foregroundStyle(Color.pluckInk)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverButtonStyle())
        .help(isExcluded ? "Click to allow copying in \(app.name) again" : "Click to exclude \(app.name)")
    }
}
