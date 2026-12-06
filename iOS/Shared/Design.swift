import PluckCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Pluck's look on iPhone and iPad, matching the Mac app: highlighter yellow and
// ink, soft rounded cards, small coloured tiles, a yellow dot for "on the clipboard".

extension Color {
    static let pluckYellow = Color(red: 1, green: 0.847, blue: 0.29)
    /// Text on yellow, in both modes.
    static let onYellow = Color(red: 0.106, green: 0.11, blue: 0.133)
    /// Ink in light mode, yellow in dark mode: the accent for controls.
    static let pluckInk = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.847, blue: 0.29, alpha: 1)
        : UIColor(red: 0.106, green: 0.11, blue: 0.133, alpha: 1) })
    /// The page behind cards, like the Mac panel's window background.
    static let page = Color(uiColor: .systemGroupedBackground)
    /// A card: white in light mode, a lifted grey in dark mode.
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    // The bold look (from the website): yellow blocks by day, black by night.
    private static func dynamic(_ light: UIColor, _ dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    private static let yellowUI = UIColor(red: 1, green: 0.847, blue: 0.29, alpha: 1)
    private static let inkUI = UIColor(red: 0.106, green: 0.11, blue: 0.133, alpha: 1)
    /// Ink, in both modes.
    static let ink = Color(uiColor: inkUI)
    /// Charcoal, for panels on ink.
    static let charcoal = Color(red: 0.165, green: 0.169, blue: 0.192)
    /// Header and poster blocks: yellow in light mode, black in dark mode.
    static let band = dynamic(yellowUI, .black)
    /// Text and marks on `band`: ink on yellow, yellow on black.
    static let onBand = dynamic(inkUI, yellowUI)
    /// Search fields and cards sitting on `band`.
    static let onBandField = dynamic(.white, UIColor(red: 0.165, green: 0.169, blue: 0.192, alpha: 1))
    /// Pills and round buttons on `band`: ink on yellow, charcoal on black.
    static let bandChip = dynamic(inkUI, UIColor(red: 0.165, green: 0.169, blue: 0.192, alpha: 1))
    /// Panels for pictures on `band`: ink by day, charcoal by night.
    static let artPanel = dynamic(inkUI, UIColor(red: 0.165, green: 0.169, blue: 0.192, alpha: 1))
    /// Main buttons: ink with yellow text by day, yellow with ink text by night.
    static let action = dynamic(inkUI, yellowUI)
    static let onAction = dynamic(yellowUI, inkUI)

    /// The row of the copy that's on the clipboard now, tinted Pluck yellow.
    static let clipboardTint = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.27, green: 0.24, blue: 0.13, alpha: 1)
            : UIColor(red: 1, green: 0.97, blue: 0.85, alpha: 1)
    })
}

/// Where a copy came from. Mac apps aren't installed here, so the name and
/// icon are guesses from the bundle ID ("com.apple.Safari" → Safari).
enum Source {
    static let thisDevice = "com.danleach.Pluck.ios"

    private struct Info { let name: String; let symbol: String; let color: Color }

    private static let known: [String: Info] = [
        thisDevice: Info(name: UIDevice.current.userInterfaceIdiom == .pad ? "This iPad" : "This iPhone",
                         symbol: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone", color: .gray),
        "Shortcuts": Info(name: "Shortcuts", symbol: "square.2.layers.3d.fill", color: .indigo),
        "Share": Info(name: "Shared", symbol: "square.and.arrow.up", color: .blue),
        "com.apple.Safari": Info(name: "Safari", symbol: "safari.fill", color: .blue),
        "com.apple.MobileSMS": Info(name: "Messages", symbol: "message.fill", color: .green),
        "com.apple.mail": Info(name: "Mail", symbol: "envelope.fill", color: .blue),
        "com.apple.Notes": Info(name: "Notes", symbol: "note.text", color: .orange),
        "com.apple.Terminal": Info(name: "Terminal", symbol: "terminal.fill", color: Color(white: 0.2)),
        "com.apple.dt.Xcode": Info(name: "Xcode", symbol: "hammer.fill", color: .blue),
        "com.apple.finder": Info(name: "Finder", symbol: "folder.fill", color: .cyan),
        "com.apple.Preview": Info(name: "Preview", symbol: "photo.fill", color: .teal),
        "com.google.Chrome": Info(name: "Chrome", symbol: "globe", color: .red),
        "com.microsoft.VSCode": Info(name: "VS Code", symbol: "chevron.left.forwardslash.chevron.right", color: .blue),
        "com.tinyspeck.slackmacgap": Info(name: "Slack", symbol: "number", color: .purple),
    ]

    private static let palette: [Color] = [.blue, .indigo, .purple, .pink, .orange, .teal, .green, .mint, .cyan]

    static func name(for bundleID: String?) -> String? {
        guard let bundleID else { return nil }
        if let info = known[bundleID] { return info.name }
        guard let last = bundleID.split(separator: ".").last else { return bundleID }
        return last.prefix(1).uppercased() + last.dropFirst()
    }

    static func symbol(for bundleID: String?) -> String? { bundleID.flatMap { known[$0]?.symbol } }

    static func color(for bundleID: String?) -> Color {
        guard let bundleID else { return .gray }
        if let info = known[bundleID] { return info.color }
        let sum = bundleID.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return palette[sum % palette.count]
    }
}

/// The small rounded tile in front of each copy, like the app icon on the Mac.
struct SourceTile: View {
    let bundleID: String?
    var size: CGFloat = 30

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
                .fill(bundleID == nil ? AnyShapeStyle(Color.primary.opacity(0.08)) : AnyShapeStyle(Source.color(for: bundleID).gradient))
            if let symbol = Source.symbol(for: bundleID) {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            } else if let name = Source.name(for: bundleID) {
                Text(String(name.prefix(1)))
                    .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            } else {
                Image(systemName: "doc.on.clipboard")
                    .font(.system(size: size * 0.44, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Yellow capsule with ink text: Pluck's main button, as on the Mac.
struct YellowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(Color.onYellow)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(Color.pluckYellow))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// "On clipboard" marker: the Mac panel's yellow dot.
struct ClipboardDot: View {
    var body: some View {
        Circle().fill(Color.pluckYellow).frame(width: 7, height: 7)
            .overlay(Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5))
    }
}

extension ClipEntry {
    /// "Safari · 5 min ago", with the image size or length when it helps.
    var meta: String {
        var parts: [String] = []
        if let image { parts.append("Image \(image.dimensions)") }
        if let name = Source.name(for: appBundleID) { parts.append(name) }
        parts.append(Self.relative.localizedString(for: date, relativeTo: Date()))
        if image == nil, text.count > 140 { parts.append("\(text.count.formatted()) characters") }
        return parts.joined(separator: " · ")
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f
    }()
}

/// The system paste control in Pluck yellow with ink text. It reads the
/// clipboard without the "Allow Paste" prompt, like SwiftUI's PasteButton,
/// which can't take these colours (it darkens yellow to gold).
struct YellowPasteButton: UIViewRepresentable {
    let types: [UTType]
    let onPaste: ([NSItemProvider]) -> Void

    final class Target: UIView {
        var onPaste: ([NSItemProvider]) -> Void = { _ in }
        override func paste(itemProviders: [NSItemProvider]) { onPaste(itemProviders) }
        override func canPaste(_ itemProviders: [NSItemProvider]) -> Bool { true }
    }

    func makeUIView(context: Context) -> Target {
        let target = Target()
        target.pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: types.map(\.identifier))
        let config = UIPasteControl.Configuration()
        config.displayMode = .iconAndLabel
        config.cornerStyle = .capsule
        // Ink with yellow text by day, yellow with ink text by night (the website's button).
        let yellow = UIColor(red: 1, green: 0.847, blue: 0.29, alpha: 1)
        let ink = UIColor(red: 0.106, green: 0.11, blue: 0.133, alpha: 1)
        config.baseBackgroundColor = UIColor { $0.userInterfaceStyle == .dark ? yellow : ink }
        config.baseForegroundColor = UIColor { $0.userInterfaceStyle == .dark ? ink : yellow }
        let control = UIPasteControl(configuration: config)
        control.target = target
        control.translatesAutoresizingMaskIntoConstraints = false
        target.addSubview(control)
        NSLayoutConstraint.activate([
            control.leadingAnchor.constraint(equalTo: target.leadingAnchor),
            control.trailingAnchor.constraint(equalTo: target.trailingAnchor),
            control.topAnchor.constraint(equalTo: target.topAnchor),
            control.bottomAnchor.constraint(equalTo: target.bottomAnchor),
        ])
        return target
    }

    func updateUIView(_ target: Target, context: Context) { target.onPaste = onPaste }
}

/// Shared sizes. On iPad, screens keep to one readable column.
enum Layout {
    static let columnWidth: CGFloat = 680
}

/// "Pluck" set like the website: Black weight, tight tracking.
struct Wordmark: View {
    var size: CGFloat = 44
    var color: Color = .onBand

    var body: some View {
        Text("Pluck")
            .font(.system(size: size, weight: .black))
            .tracking(-size * 0.05)
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small uppercase section labels, like the website's tags.
struct SectionTag: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .heavy))
            .tracking(1.5)
            .foregroundStyle(.secondary)
    }
}

/// A small solid yellow tag, such as "NOW" on the copy that's on the clipboard.
struct YellowTag: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .black))
            .tracking(0.8)
            .foregroundStyle(Color.onYellow)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.pluckYellow))
    }
}

/// The main button, as on the website: ink with yellow text (yellow with ink at night).
struct ActionButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .heavy))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .foregroundStyle(Color.onAction)
            .background(Capsule().fill(Color.action))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
