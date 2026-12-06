import PluckCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
final class KeyboardModel: ObservableObject {
    struct Actions {
        var insert: (String) -> Void = { _ in }
        var deleteBackward: () -> Void = {}
        var nextKeyboard: () -> Void = {}
    }

    @Published private(set) var entries: [ClipEntry] = []
    @Published private(set) var fullAccess = false
    @Published var showsGlobe = true
    @Published var toast: String?
    var actions = Actions()
    private var storage: PhoneStorage?

    func reload(fullAccess: Bool) {
        self.fullAccess = fullAccess
        guard fullAccess else { entries = []; return }
        if storage == nil { storage = try? PhoneStorage() }
        let saved = storage?.load() ?? []
        entries = saved.filter(\.pinned) + saved.filter { !$0.pinned }
    }

    func use(_ entry: ClipEntry) {
        UIDevice.current.playInputClick()
        if let image = entry.image {
            // Images can't be typed: put the image on the clipboard to paste.
            guard let png = storage?.loadImage(hash: image.hash) else { return }
            UIPasteboard.general.setData(png, forPasteboardType: UTType.png.identifier)
            show("Image copied. Touch and hold to paste.")
        } else {
            actions.insert(entry.text)
        }
    }

    /// Sends what's on the clipboard to the app's inbox; it joins the history when Pluck opens.
    func saveClipboard() {
        let pb = UIPasteboard.general
        var item = PhoneStorage.InboxItem(date: Date())
        item.source = Source.thisDevice
        if pb.hasImages, let data = pb.data(forPasteboardType: UTType.png.identifier) ?? pb.image?.pngData() {
            item.imageData = data
        } else if let text = pb.string, !text.isEmpty {
            item.text = text
        } else {
            show("The clipboard is empty")
            return
        }
        do {
            try storage?.addToInbox(item)
            show("Saved. It joins your history when Pluck opens.")
        } catch {
            show("Couldn't save")
        }
    }

    private func show(_ message: String) {
        withAnimation(.spring(duration: 0.25)) { toast = message }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { if toast == message { toast = nil } }
        }
    }
}

struct KeyboardView: View {
    @ObservedObject var model: KeyboardModel

    var body: some View {
        VStack(spacing: 6) {
            topBar
            if !model.fullAccess {
                fullAccessHelp
            } else if model.entries.isEmpty {
                empty
            } else {
                list
            }
            bottomBar
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .overlay(alignment: .top) {
            if let toast = model.toast {
                HStack(spacing: 7) {
                    ClipboardDot()
                    Text(toast).font(.system(size: 13, weight: .semibold))
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                .padding(.top, 44)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.onYellow)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.pluckYellow))
                Text("Pluck").font(.system(size: 15, weight: .bold))
            }
            .padding(.leading, 6)
            Spacer()
            if model.fullAccess {
                Button(action: model.saveClipboard) {
                    Label("Save Clipboard", systemImage: "plus")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.onYellow)
                        .padding(.horizontal, 12).frame(height: 30)
                        .background(Capsule().fill(Color.pluckYellow))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 34)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(model.entries) { entry in
                    Button { model.use(entry) } label: { KeyboardClipRow(entry: entry) }
                        .buttonStyle(KeyStyle())
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var fullAccessHelp: some View {
        VStack(spacing: 8) {
            Image(systemName: "lock.open").font(.system(size: 24, weight: .light)).foregroundStyle(.secondary)
            Text("Allow Full Access to see your history").font(.system(size: 15, weight: .semibold))
            Text("Settings → General → Keyboard → Keyboards → Pluck → Allow Full Access. Pluck uses it only to read your history and clipboard, which stay encrypted on this device.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "doc.on.clipboard").font(.system(size: 24, weight: .light)).foregroundStyle(.tertiary)
            Text("Nothing copied yet").font(.system(size: 15, weight: .semibold))
            Text("Tap Save Clipboard, or copy something on your Mac with iCloud sync on.")
                .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var bottomBar: some View {
        HStack(spacing: 6) {
            if model.showsGlobe {
                key(systemImage: "globe", width: 46, action: model.actions.nextKeyboard)
                    .accessibilityLabel("Next keyboard")
            }
            Button { model.actions.insert(" ") } label: {
                Text("space").font(.system(size: 15)).frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(KeyStyle())
            key(systemImage: "delete.left", width: 52, action: model.actions.deleteBackward)
                .accessibilityLabel("Delete")
            key(systemImage: "return", width: 64) { model.actions.insert("\n") }
                .accessibilityLabel("Return")
        }
    }

    private func key(systemImage: String, width: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .regular))
                .frame(width: width, height: 42)
        }
        .buttonStyle(KeyStyle(dark: true))
    }
}

/// A key or row on the keyboard: rounded, with the system keyboard's lift and press.
private struct KeyStyle: ButtonStyle {
    var dark = false
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fill(pressed: configuration.isPressed))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.25), radius: 0, y: 1)
            )
    }

    private func fill(pressed: Bool) -> Color {
        let light = scheme == .light
        if dark != pressed {
            return light ? Color(white: 0.68) : Color(white: 0.27)
        }
        return light ? .white : Color(white: 0.42)
    }
}

private struct KeyboardClipRow: View {
    let entry: ClipEntry

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            SourceTile(bundleID: entry.appBundleID, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                if let image = entry.image {
                    Label("Image \(image.dimensions)", systemImage: "photo")
                        .font(.system(size: 15))
                } else {
                    Text(ClipboardHistory.menuTitle(for: entry.text, maxLength: 120))
                        .font(.system(size: 15))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Text(entry.meta).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if entry.pinned {
                Image(systemName: "pin.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}
