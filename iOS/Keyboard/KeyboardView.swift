import PluckCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
final class KeyboardModel: ObservableObject {
    struct Actions {
        var insert: (String) -> Void = { _ in }
        var deleteBackward: () -> Void = {}
        var deleteWord: () -> Void = {}
        var nextKeyboard: () -> Void = {}
    }

    @Published private(set) var entries: [ClipEntry] = []
    @Published private(set) var fullAccess = false
    @Published var showsGlobe = true
    @Published var toast: String?
    @Published var filter: Filter = .all
    var actions = Actions()

    /// Quick filters above the list (a keyboard has no room for a search field).
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All", pinned = "Pinned", links = "Links", images = "Images"
        var id: Self { self }
    }

    /// The filters worth showing: only those that match something.
    var filters: [Filter] {
        guard entries.count > 5 else { return [] }
        let shown = Filter.allCases.filter { $0 == .all || !matching($0).isEmpty }
        return shown.count > 1 ? shown : []
    }

    var shown: [ClipEntry] { matching(filter) }

    private func matching(_ filter: Filter) -> [ClipEntry] {
        switch filter {
        case .all: entries
        case .pinned: entries.filter(\.pinned)
        case .links: entries.filter { $0.kind == .link }
        case .images: entries.filter(\.isImage)
        }
    }
    private var storage: PhoneStorage?

    func reload(fullAccess: Bool) {
        self.fullAccess = fullAccess
        guard fullAccess else { entries = []; return }
        if storage == nil { storage = try? PhoneStorage() }
        let saved = storage?.load() ?? []
        entries = saved.filter(\.pinned) + saved.filter { !$0.pinned }
        if !filters.contains(filter) { filter = .all }
    }

    /// One press of delete: a character, with the system click and a tap you can feel.
    func deleteOnce() {
        UIDevice.current.playInputClick()
        haptic.impactOccurred(intensity: 0.6)
        actions.deleteBackward()
    }

    /// Holding delete: like the system keyboard, it repeats after a moment,
    /// then speeds up and takes whole words.
    func deleteHeld(step: Int) {
        haptic.impactOccurred(intensity: 0.5)
        if step >= 12 { actions.deleteWord() } else { actions.deleteBackward() }
    }

    private let haptic = UIImpactFeedbackGenerator(style: .light)

    // MARK: Image thumbnails

    /// Small thumbnails, made one at a time: a keyboard has little memory to spare.
    private let thumbnails: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        return cache
    }()
    private var thumbnailQueue: Task<Void, Never>?

    func cachedThumbnail(_ image: ClipImage) -> UIImage? {
        thumbnails.object(forKey: image.hash as NSString)
    }

    func thumbnail(_ image: ClipImage) async -> UIImage? {
        if let cached = cachedThumbnail(image) { return cached }
        // Very large images would need too much memory to open here.
        guard image.byteCount <= 12 * 1024 * 1024, let storage else { return nil }
        let previous = thumbnailQueue
        let job = Task.detached(priority: .userInitiated) { () -> UIImage? in
            await previous?.value
            guard let data = storage.loadImage(hash: image.hash),
                  let cg = PhoneImage.thumbnail(data, maxPixels: 180) else { return nil }
            return UIImage(cgImage: cg)
        }
        thumbnailQueue = Task { _ = await job.value }
        let thumb = await job.value
        if let thumb { thumbnails.setObject(thumb, forKey: image.hash as NSString) }
        return thumb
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
            // Paper, as in the app: "Pluck." and Save Clipboard, no bar of colour.
            topBar
                .padding(.top, 8)
                .padding(.bottom, 2)
                .padding(.horizontal, 6)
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
            PaperWordmark(size: 21)
                .padding(.leading, 2)
            Spacer()
            if model.fullAccess {
                Button(action: model.saveClipboard) {
                    Label("Save clipboard", systemImage: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.onYellow)
                        .padding(.horizontal, 13).frame(height: 32)
                        .background(Capsule().fill(Color.pluckYellow))
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 30)
    }

    private var list: some View {
        VStack(spacing: 6) {
            if !model.filters.isEmpty { filterBar }
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(model.shown) { entry in
                        Button { model.use(entry) } label: { KeyboardClipRow(model: model, entry: entry) }
                            .buttonStyle(KeyStyle())
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
            .modifier(NoScrollEdgeEffect())
        }
    }

    private var filterBar: some View {
        HStack(spacing: 18) {
            ForEach(model.filters) { f in
                Button { model.filter = f } label: {
                    PaperFilterLabel(title: f.rawValue, on: model.filter == f, size: 14)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 6)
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
            Text("Copy something, then tap Save clipboard. With iCloud sync on, copies from your Mac show up here too.")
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
            DeleteKey(model: model)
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
    @ObservedObject var model: KeyboardModel
    let entry: ClipEntry
    @State private var thumbnail: UIImage?

    static func fit(_ size: CGSize, maxWidth: CGFloat, maxHeight: CGFloat) -> CGSize {
        guard size.width > 0, size.height > 0 else { return CGSize(width: maxHeight, height: maxHeight) }
        let scale = min(maxWidth / size.width, maxHeight / size.height)
        return CGSize(width: size.width * scale, height: size.height * scale)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: KindTile.symbol(for: entry.kind))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 16)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 2) {
                if let image = entry.image {
                    if let thumb = thumbnail ?? model.cachedThumbnail(image) {
                        // Sized to the picture itself, so the rounded corners fit it. No border.
                        let size = Self.fit(thumb.size, maxWidth: 160, maxHeight: 56)
                        Image(uiImage: thumb)
                            .resizable()
                            .frame(width: size.width, height: size.height)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    } else {
                        Label("Image \(image.dimensions)", systemImage: "photo")
                            .font(.system(size: 15))
                    }
                } else {
                    Text(ClipboardHistory.menuTitle(for: entry.text, maxLength: 120))
                        .font(.system(size: 15))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Text(entry.meta).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            // Pinned: a yellow pin, as in the app.
            if entry.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .rotationEffect(.degrees(45))
                    .foregroundStyle(Color.pluckYellow)
                    .padding(.top, 3)
                    .accessibilityLabel("Pinned")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: entry.image?.hash) {
            if let image = entry.image { thumbnail = await model.thumbnail(image) }
        }
        .contentShape(Rectangle())
    }
}

/// Delete that repeats while held: once on touch, again after half a second,
/// then every tenth of a second, switching to whole words after a while.
private struct DeleteKey: View {
    @ObservedObject var model: KeyboardModel
    @State private var pressed = false
    @State private var repeater: Task<Void, Never>?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Image(systemName: pressed ? "delete.left.fill" : "delete.left")
            .font(.system(size: 17, weight: .regular))
            .frame(width: 52, height: 42)
            .foregroundStyle(.primary)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(pressed ? (scheme == .light ? Color.white : Color(white: 0.42))
                                  : (scheme == .light ? Color(white: 0.68) : Color(white: 0.27)))
                    .shadow(color: .black.opacity(scheme == .dark ? 0.4 : 0.25), radius: 0, y: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in if !pressed { start() } }
                    .onEnded { _ in stop() }
            )
            .accessibilityElement()
            .accessibilityLabel("Delete")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.deleteOnce() }
            .onDisappear { stop() }
    }

    private func start() {
        pressed = true
        model.deleteOnce()
        repeater = Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.5))
            var step = 0
            while !Task.isCancelled {
                model.deleteHeld(step: step)
                step += 1
                try? await Task.sleep(for: .seconds(step < 12 ? 0.1 : 0.2))
            }
        }
    }

    private func stop() {
        pressed = false
        repeater?.cancel()
        repeater = nil
    }
}

/// iOS 26 blurs content under a scroll view's edges; in the keyboard that hid the top copy.
private struct NoScrollEdgeEffect: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.scrollEdgeEffectHidden(true, for: .all)
        } else {
            content
        }
    }
}
