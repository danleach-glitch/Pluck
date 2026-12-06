import SwiftUI

/// Flat About card: a yellow band with the pulled-line mark, then the facts.
/// Shown in a window with no title bar; Esc, clicking away or × closes it.
struct AboutView: View {
    let close: () -> Void

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Color.pluckYellow
                PulledLineMark()
                    .frame(width: 132, height: 112)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.pluckInk)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.pluckInk.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .padding(14)
                .help("Close")
            }
            .frame(height: 210)

            VStack(alignment: .leading, spacing: 6) {
                Text("Pluck")
                    .font(.system(size: 34, weight: .heavy))
                    .tracking(-0.5)
                Text("Select text anywhere. It's already copied.")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    linkButton("GitHub", symbol: "chevron.left.forwardslash.chevron.right", url: ProjectLinks.repo)
                    linkButton("Send Feedback", symbol: "bubble.left", url: ProjectLinks.feedback)
                }
                .padding(.top, 12)
                Spacer(minLength: 18)
                HStack {
                    Text(version).textSelection(.enabled)
                    Spacer()
                    Text("© 2026 Dan Leach")
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 340, height: 420)
        // Drag anywhere but the close button to move the card.
        .gesture(WindowDragGesture())
    }

    private func linkButton(_ title: String, symbol: String, url: URL) -> some View {
        Link(destination: url) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
        .help(url.absoluteString)
    }
}

enum ProjectLinks {
    static let repo = URL(string: "https://github.com/danleach-glitch/Pluck")!
    static let feedback = URL(string: "https://github.com/danleach-glitch/Pluck/issues/new/choose")!
}

/// The app's mark drawn flat: ink lines with one white line pulled out.
struct PulledLineMark: View {
    var body: some View {
        GeometryReader { geo in
            let u = geo.size.width / 72 // design grid: 72 × 61
            ZStack(alignment: .topLeading) {
                bar(0, 0, 60, u)
                RoundedRectangle(cornerRadius: 4.5 * u)
                    .strokeBorder(Color.pluckInk.opacity(0.35), style: StrokeStyle(lineWidth: 1.5 * u, dash: [3 * u, 3 * u]))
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
    }

    private func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ u: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 4.5 * u)
            .fill(Color.pluckInk)
            .frame(width: w * u, height: 9 * u)
            .offset(x: x * u, y: y * u)
    }
}
