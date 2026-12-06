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
    static let band = dynamic(yellowUI, nightUI)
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
    /// The history list: flat white by day, black by night (no grey cards).
    static let flat = dynamic(.white, nightUI)
    /// Night: a soft near-black (pure black was too harsh).
    static let nightUI = UIColor(red: 0.09, green: 0.094, blue: 0.11, alpha: 1)

    // Paper (as on the Mac): hairlines, not boxes; yellow as a highlighter.
    /// Hairlines between rows and under the search.
    static let paperLine = dynamic(UIColor(red: 0.925, green: 0.925, blue: 0.937, alpha: 1),
                                   UIColor(red: 0.149, green: 0.153, blue: 0.176, alpha: 1))
    /// The copy on the clipboard: solid yellow by day, a lifted grey at night.
    static let paperSelected = dynamic(yellowUI, UIColor(red: 0.149, green: 0.153, blue: 0.176, alpha: 1))
    /// The full stop in "Pluck." and the pin: deep yellow on white, Pluck yellow at night.
    static let paperDot = dynamic(UIColor(red: 0.85, green: 0.68, blue: 0, alpha: 1), yellowUI)
}

/// "Pluck." on paper: Black weight, tight tracking, a yellow full stop.
struct PaperWordmark: View {
    var size: CGFloat = 30
    var body: some View {
        (Text("Pluck") + Text(".").foregroundColor(.paperDot))
            .font(.system(size: size, weight: .black))
            .tracking(-size * 0.045)
            .accessibilityLabel("Pluck")
            .accessibilityAddTraits(.isHeader)
    }
}

/// A filter or tab as a word: the active one is bold with a highlighter
/// stroke under it by day, and bold yellow at night.
struct PaperFilterLabel: View {
    let title: String
    let on: Bool
    var size: CGFloat = 15
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(title)
            .font(.system(size: size, weight: on ? .bold : .regular))
            .foregroundStyle(on ? (scheme == .dark ? Color.pluckYellow : Color.primary) : Color.secondary)
            .background(alignment: .bottom) {
                if on && scheme == .light {
                    Rectangle().fill(Color.pluckYellow.opacity(0.9))
                        .frame(height: size * 0.5)
                        .padding(.horizontal, -1)
                }
            }
            .contentShape(Rectangle())
    }
}

/// "On clipboard" in full Pluck yellow: a yellow tag by day (ink on the yellow
/// row), a yellow dot and yellow words at night.
struct OnClipboardMark: View {
    var onYellow = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark {
            HStack(spacing: 4) {
                Circle().fill(Color.pluckYellow).frame(width: 6, height: 6)
                Text("On clipboard").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.pluckYellow)
            }
        } else {
            Text("On clipboard")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(onYellow ? Color.pluckYellow : Color.onYellow)
                .padding(.horizontal, 6).padding(.vertical, 1.5)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(onYellow ? Color.ink : Color.pluckYellow))
        }
    }
}

/// A note with a yellow edge, and its action as a word.
struct PaperNote: View {
    let text: String
    var title: String? = nil
    let action: String
    let perform: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                if let title { Text(title).font(.system(.subheadline, weight: .semibold)) }
                Text(text).font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Button(action, action: perform)
                .font(.system(.subheadline, weight: .bold))
                .foregroundStyle(Color.primary)
                .buttonStyle(.plain)
        }
        .padding(.vertical, 10)
        .padding(.leading, 14)
        .overlay(alignment: .leading) { Rectangle().fill(Color.pluckYellow).frame(width: 3) }
    }
}

/// Paper buttons: a word in a hairline capsule (red words for destructive ones).
struct PaperButtonStyle: ButtonStyle {
    var destructive = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(destructive ? Color.red : Color.primary)
            .padding(.horizontal, 14)
            .frame(height: 34)
            .background(Capsule().fill(Color.primary.opacity(configuration.isPressed ? 0.08 : 0)))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.18), lineWidth: 1))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.4)
    }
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
/// What a copy is (text, link, image, files) as a yellow tile with an ink
/// symbol; inverted (ink tile, yellow symbol) on a yellow row.
struct KindTile: View {
    let kind: ClipKind
    var size: CGFloat = 30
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
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(inverted ? Color.pluckYellow : Color.onYellow)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(inverted ? Color.ink : Color.pluckYellow))
            .accessibilityHidden(true)
    }
}

struct YellowTag: View {
    let text: String
    /// Ink with yellow text, for use on a yellow background.
    var inverted = false
    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .black))
            .tracking(0.8)
            .foregroundStyle(inverted ? Color.pluckYellow : Color.onYellow)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(inverted ? Color.ink : Color.pluckYellow))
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

/// Keeps the swipe-from-the-edge back gesture when a screen hides its
/// navigation bar (UIKit turns it off with the bar).
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
