import SwiftUI

/// About, matching the Mac's card: a yellow band with the pulled-line mark,
/// then the name, what it does, yellow links and the version.
struct AboutScreen: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Color.pluckYellow.ignoresSafeArea(edges: .top)
                PulledLineMark()
                    .frame(width: 150, height: 127)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Color.onYellow)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.onYellow.opacity(0.1)))
                }
                .accessibilityLabel("Close")
                .padding(16)
            }
            .frame(height: 260)

            VStack(alignment: .leading, spacing: 8) {
                Text("Pluck")
                    .font(.system(size: 38, weight: .heavy))
                    .tracking(-0.5)
                Text("Everything you copy, kept for you. On your Mac, select text and it's already copied.")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    link("GitHub", symbol: "chevron.left.forwardslash.chevron.right", url: AboutLinks.repo)
                    link("Send Feedback", symbol: "bubble.left", url: AboutLinks.feedback)
                }
                .padding(.top, 14)
                link("Privacy Policy", symbol: "hand.raised", url: AboutLinks.privacy)
                    .padding(.top, 2)
                Spacer(minLength: 20)
                HStack {
                    Text(version).textSelection(.enabled)
                    Spacer()
                    Text("© 2026 Dan Leach")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.page)
        }
    }

    private func link(_ title: String, symbol: String, url: URL) -> some View {
        Link(destination: url) {
            Label(title, systemImage: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.onYellow)
                .padding(.horizontal, 16)
                .frame(height: 40)
                .background(Capsule().fill(Color.pluckYellow))
        }
    }
}

enum AboutLinks {
    static let repo = URL(string: "https://github.com/danleach-glitch/Pluck")!
    static let feedback = URL(string: "https://github.com/danleach-glitch/Pluck/issues/new/choose")!
    static let privacy = URL(string: "https://github.com/danleach-glitch/Pluck/blob/main/PRIVACY.md")!
}

/// The app's mark drawn flat, as on the Mac's About card: ink lines with one
/// white line pulled out.
struct PulledLineMark: View {
    var body: some View {
        GeometryReader { geo in
            let u = geo.size.width / 72 // design grid: 72 × 61
            ZStack(alignment: .topLeading) {
                bar(0, 0, 60, u)
                RoundedRectangle(cornerRadius: 4.5 * u)
                    .strokeBorder(Color.onYellow.opacity(0.35), style: StrokeStyle(lineWidth: 1.5 * u, dash: [3 * u, 3 * u]))
                    .frame(width: 60 * u, height: 9 * u)
                    .offset(y: 19 * u)
                bar(0, 38, 60, u)
                bar(0, 52, 40, u)
                RoundedRectangle(cornerRadius: 6.5 * u)
                    .fill(.white)
                    .frame(width: 60 * u, height: 13 * u)
                    .offset(x: 12 * u, y: 13 * u)
            }
        }
        .accessibilityHidden(true)
    }

    private func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ u: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4.5 * u)
            .fill(Color.onYellow)
            .frame(width: w * u, height: 9 * u)
            .offset(x: x * u, y: y * u)
    }
}
