import PluckCore
import SwiftUI
import UIKit

/// First launch: what Pluck does on iPhone, how copies get in, iCloud sync
/// with the Mac and the keyboard. Each page has one thing to do. Settings →
/// How Pluck Works shows it again; run with -PluckOnboarding to force it.
struct OnboardingScreen: View {
    @ObservedObject var store: PhoneStore
    var onFinish: () -> Void
    @AppStorage(PhonePref.syncEnabled) private var syncEnabled = false
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var page = Self.firstPage
    @State private var keyboardReady = KeyboardStatus.hasFullAccess

    enum Page: Int, CaseIterable { case welcome, saving, sync, keyboard }

    /// Debug builds open on another page with `-PluckOnboardingPage <n>`, for screenshots.
    private static var firstPage: Page {
        #if DEBUG
        return Page(rawValue: UserDefaults.standard.integer(forKey: "PluckOnboardingPage")) ?? .welcome
        #else
        return .welcome
        #endif
    }

    private var pages: [Page] { Page.allCases.filter { $0 != .sync || store.sync != nil || Self.debugAllPages } }

    /// Debug builds: `-PluckOnboardingAllPages` shows the iCloud page in builds
    /// without iCloud (the simulator), `-PluckOnboardingDemoSync` turns sync on
    /// after a moment, to record the animation.
    private static let debugAllPages: Bool = {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-PluckOnboardingAllPages")
        #else
        false
        #endif
    }()

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                if page != pages.last {
                    Button("Skip") { onFinish() }
                        .font(.system(.body, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(height: 44)
            .padding(.horizontal, 20)

            TabView(selection: $page) {
                ForEach(pages, id: \.self) { p in
                    content(p).tag(p).padding(.horizontal, 28)
                        .environment(\.pageActive, p == page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .animation(.spring(duration: 0.4), value: page)

            dots.padding(.bottom, 20)
            actions
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
        }
        .background(Color.page.ignoresSafeArea())
        .tint(.pluckInk)
        #if DEBUG
        .task {
            guard ProcessInfo.processInfo.arguments.contains("-PluckOnboardingDemoSync") else { return }
            syncEnabled = false
            try? await Task.sleep(for: .seconds(2.2))
            withAnimation(.spring(duration: 0.35)) { syncEnabled = true }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            // Back from the Settings app: did the keyboard get Full Access?
            if phase == .active { keyboardReady = KeyboardStatus.hasFullAccess }
        }
    }

    // MARK: Pages

    @ViewBuilder private func content(_ p: Page) -> some View {
        switch p {
        case .welcome:
            PageLayout(title: "Everything you copy,\nkept for you",
                       text: "Pluck keeps a history of what you copy, so the link from this morning is one tap away. It's private: your copies are encrypted on your devices.") {
                WelcomeArt()
            }
        case .saving:
            PageLayout(title: "Save a copy in one tap",
                       text: "iPhone doesn't let apps watch the clipboard, so you choose what Pluck keeps. Here are three ways:") {
                VStack(spacing: 10) {
                    WayRow(symbol: "doc.on.clipboard", tint: .indigo, title: "Paste",
                           text: "Copy something, open Pluck, tap Paste.")
                        .reveal(0.05, dy: 0, dx: 40)
                    WayRow(symbol: "square.and.arrow.up", tint: .blue, title: "Share",
                           text: "In any app, tap Share, then Save to Pluck.")
                        .reveal(0.15, dy: 0, dx: 40)
                    WayRow(symbol: "square.2.layers.3d.fill", tint: .purple, title: "Shortcuts",
                           text: "Save the clipboard with Back Tap or the Action button.")
                        .reveal(0.25, dy: 0, dx: 40)
                }
            }
        case .sync:
            PageLayout(title: "Your Mac's copies,\non your iPhone",
                       text: "With iCloud sync on here and in Pluck on your Mac, everything you copy on either shows up on both. Delete a copy and it goes everywhere.") {
                SyncArt(on: syncEnabled)
            } footer: {
                Label("Encrypted with a key only your devices have. Apple can't read your copies.", systemImage: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .keyboard:
            PageLayout(title: "Type a copy anywhere",
                       text: "The Pluck keyboard shows your history in any app. Tap a copy to type it, then switch back with the globe key.") {
                KeyboardArt()
            } footer: {
                if keyboardReady {
                    Label("The Pluck keyboard is ready", systemImage: "checkmark.circle.fill")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(.green)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        StepRow(n: 1, text: "Tap **Open Settings** below, then **Keyboards**")
                        StepRow(n: 2, text: "Turn on **Pluck**")
                        StepRow(n: 3, text: "Turn on **Allow Full Access**, so it can read your history")
                    }
                }
            }
        }
    }

    // MARK: Buttons

    @ViewBuilder private var actions: some View {
        VStack(spacing: 6) {
            switch page {
            case .welcome, .saving:
                primary("Continue") { next() }
                secondary(" ") {}.hidden()
            case .sync:
                if syncEnabled {
                    primary("Continue") { next() }
                    Label("Sync is on. Turn it on in Pluck on your Mac too.", systemImage: "checkmark")
                        .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                        .frame(height: 36)
                } else {
                    primary("Turn On iCloud Sync") {
                        withAnimation(.spring(duration: 0.35)) { syncEnabled = true }
                    }
                    secondary("Not Now") { next() }
                }
            case .keyboard:
                if keyboardReady {
                    primary("Start Using Pluck") { onFinish() }
                    secondary(" ") {}.hidden()
                } else {
                    primary("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    secondary("Done") { onFinish() }
                }
            }
        }
    }

    private func primary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.body, weight: .semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .foregroundStyle(Color.onYellow)
                .background(Capsule().fill(Color.pluckYellow))
        }
        .buttonStyle(PressStyle())
    }

    private func secondary(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(.body, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(height: 36)
    }

    private var dots: some View {
        HStack(spacing: 7) {
            ForEach(pages, id: \.self) { p in
                Capsule()
                    .fill(p == page ? Color.pluckInk : Color.primary.opacity(0.18))
                    .frame(width: p == page ? 20 : 7, height: 7)
            }
        }
        .animation(.spring(duration: 0.3), value: page)
        .accessibilityElement()
        .accessibilityLabel("Page \((pages.firstIndex(of: page) ?? 0) + 1) of \(pages.count)")
    }

    private func next() {
        guard let i = pages.firstIndex(of: page), i + 1 < pages.count else { return onFinish() }
        withAnimation(.spring(duration: 0.4)) { page = pages[i + 1] }
    }
}

// MARK: Layout

private struct PageLayout<Art: View, Footer: View>: View {
    let title: String
    let text: String
    @ViewBuilder let art: () -> Art
    @ViewBuilder var footer: () -> Footer

    init(title: String, text: String, @ViewBuilder art: @escaping () -> Art,
         @ViewBuilder footer: @escaping () -> Footer = { EmptyView() }) {
        self.title = title; self.text = text; self.art = art; self.footer = footer
    }

    var body: some View {
        GeometryReader { geo in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                art()
                    .reveal(0, dy: 0, scale: 0.9)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 230)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                Text(title)
                    .font(.system(size: 30, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                    .reveal(0.12)
                    .padding(.bottom, 12)
                Text(text)
                    .font(.system(size: 17))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .reveal(0.2)
                    .padding(.bottom, 20)
                footer().reveal(0.3)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .frame(maxWidth: .infinity, minHeight: geo.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct WayRow: View {
    let symbol: String, tint: Color, title: String, text: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.gradient))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.body, weight: .semibold))
                Text(text).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.card))
    }
}

private struct StepRow: View {
    let n: Int, text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(Color.onYellow)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.pluckYellow))
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
            Text(text).font(.subheadline)
        }
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: Art

/// The app icon over a fanned stack of copies, like the Mac panel's rows.
private struct WelcomeArt: View {
    @Environment(\.pageActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var float = false

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.pluckYellow.opacity(0.35), .clear], center: .center,
                                     startRadius: 10, endRadius: 150))
                .frame(width: 300, height: 300)
            MiniCard(source: "com.apple.Safari", text: "apple.com/newsroom", meta: "Safari · 2 min ago")
                .rotationEffect(.degrees(shown ? -6 : 0)).offset(x: shown ? -26 : 0, y: shown ? -80 : 0)
            MiniCard(source: "com.apple.MobileSMS", text: "Gate B32, boarding 18:40", meta: "Messages · 1 hr ago")
                .rotationEffect(.degrees(shown ? 5 : 0)).offset(x: shown ? 30 : 0, y: shown ? 80 : 0)
            Image("Logo")
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                .offset(y: float ? -5 : 5)
                .animation(reduceMotion ? nil : .easeInOut(duration: 2.2).repeatForever(), value: float)
        }
        .onChange(of: active, initial: true) { _, active in
            guard active else { shown = false; return }
            withAnimation(.spring(duration: 0.8, bounce: 0.35).delay(0.2)) { shown = true }
            float = true
        }
    }
}

private struct MiniCard: View {
    let source: String, text: String, meta: String
    var onClipboard = false

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            SourceTile(bundleID: source, size: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(text).font(.system(size: 13, weight: .medium)).lineLimit(1)
                HStack(spacing: 4) {
                    if onClipboard { ClipboardDot() }
                    Text(meta)
                }
                .font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 220)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
    }
}

/// A Mac and an iPhone with copies flowing between them through a padlocked cloud.
private struct SyncArt: View {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var travel = false

    var body: some View {
        HStack(spacing: 0) {
            device("laptopcomputer", "Mac")
                .reveal(0.15, dy: 0, dx: -40)
            ZStack {
                Capsule().fill(Color.primary.opacity(0.08)).frame(height: 4)
                if on {
                    // A copy going back and forth between the devices.
                    Image(systemName: "doc.on.clipboard.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.onYellow)
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.pluckYellow))
                        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                        .offset(x: travel ? 34 : -34)
                        .animation(reduceMotion ? nil : .easeInOut(duration: 1.3).repeatForever(), value: travel)
                        .transition(.scale.combined(with: .opacity))
                        .onAppear { travel = true }
                        .onDisappear { travel = false }
                } else {
                    HStack(spacing: 10) {
                        ForEach(0..<3) { _ in Circle().fill(Color.primary.opacity(0.2)).frame(width: 7, height: 7) }
                    }
                }
                Image(systemName: on ? "lock.icloud.fill" : "icloud")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(on ? Color.blue : Color.secondary)
                    .frame(width: 58, height: 58)
                    .background(Circle().fill(Color.card).shadow(color: .black.opacity(0.1), radius: 8, y: 3))
                    .offset(y: -46)
                    .contentTransition(.symbolEffect(.replace))
                    .reveal(0.35, dy: 12, scale: 0.6)
            }
            .frame(width: 110)
            device(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone",
                   UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")
                .reveal(0.15, dy: 0, dx: 40)
        }
        .padding(.top, 40)
        .accessibilityHidden(true)
    }

    private func device(_ symbol: String, _ name: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(Color.pluckInk)
                .frame(width: 92, height: 92)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.card))
                .overlay(alignment: .topTrailing) {
                    if on {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20)).foregroundStyle(.white, .green)
                            .offset(x: 6, y: -6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
            Text(name).font(.system(.subheadline, weight: .medium)).foregroundStyle(.secondary)
        }
    }
}

/// The keyboard as it looks in another app: a text field, then the history.
private struct KeyboardArt: View {
    @Environment(\.pageActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let copy = "Gate B32, boarding 18:40"
    @State private var typed = ""
    @State private var pressed = false
    @State private var blink = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 1) {
                Text("See you at " + typed).foregroundStyle(.primary).lineLimit(1)
                Rectangle().fill(Color.blue).frame(width: 2, height: 18)
                    .opacity(blink ? 0.15 : 1)
                    .animation(.easeInOut(duration: 0.5).repeatForever(), value: blink)
                Spacer(minLength: 0)
            }
            .font(.system(size: 15))
            .padding(.horizontal, 14).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.card))
            .padding(.bottom, 10)

            VStack(spacing: 6) {
                HStack {
                    Image("Logo").resizable().frame(width: 16, height: 16)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text("Pluck").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Image(systemName: "globe").font(.system(size: 13)).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
                chip("Gate B32, boarding 18:40", "com.apple.MobileSMS", highlighted: true)
                chip("apple.com/newsroom", "com.apple.Safari")
                chip("Flat 4, 21 Hill Street", "com.apple.Notes")
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(uiColor: .systemGray5)))
        }
        .frame(maxWidth: 300)
        .accessibilityHidden(true)
        .onAppear { blink = true }
        .task(id: active) {
            typed = ""
            guard active else { return }
            if reduceMotion { typed = Self.copy; return }
            // Tap the copy, watch it type, pause, start over.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(.spring(duration: 0.2)) { pressed = true }
                try? await Task.sleep(for: .seconds(0.2))
                withAnimation(.spring(duration: 0.3)) { pressed = false }
                for ch in Self.copy {
                    guard !Task.isCancelled else { return }
                    typed.append(ch)
                    try? await Task.sleep(for: .seconds(0.035))
                }
                try? await Task.sleep(for: .seconds(2.2))
                typed = ""
            }
        }
    }

    private func chip(_ text: String, _ source: String, highlighted: Bool = false) -> some View {
        HStack(spacing: 8) {
            SourceTile(bundleID: source, size: 20)
            Text(text).font(.system(size: 13, weight: highlighted ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(highlighted ? Color.onYellow : Color.primary)
            Spacer(minLength: 0)
            if highlighted {
                Image(systemName: "hand.tap.fill").font(.system(size: 12)).foregroundStyle(Color.onYellow)
            }
        }
        .padding(.horizontal, 10).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(highlighted ? Color.pluckYellow : Color(uiColor: .systemBackground)))
        .scaleEffect(highlighted && pressed ? 0.94 : 1)
    }
}

// MARK: Motion

private struct PageActiveKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// Whether this onboarding page is the one on screen, so it can animate in each time.
    var pageActive: Bool {
        get { self[PageActiveKey.self] }
        set { self[PageActiveKey.self] = newValue }
    }
}

/// Fades and slides a view in when its page comes on screen; resets when the
/// page leaves, so going back replays it. Reduce Motion shows it in place.
private struct Reveal: ViewModifier {
    let delay: Double, dx: CGFloat, dy: CGFloat, scale: CGFloat
    @Environment(\.pageActive) private var active
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let still = shown || reduceMotion
        content
            .opacity(shown ? 1 : 0)
            .offset(x: still ? 0 : dx, y: still ? 0 : dy)
            .scaleEffect(still ? 1 : scale)
            .onChange(of: active, initial: true) { _, active in
                guard active else { shown = false; return }
                withAnimation(.spring(duration: 0.6, bounce: 0.25).delay(delay)) { shown = true }
            }
    }
}

extension View {
    fileprivate func reveal(_ delay: Double, dy: CGFloat = 16, dx: CGFloat = 0, scale: CGFloat = 1) -> some View {
        modifier(Reveal(delay: delay, dx: dx, dy: dy, scale: scale))
    }
}
