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
        VStack(alignment: .leading, spacing: 0) {
            // The poster card from the website: yellow (black at night), a big "Pluck."
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    Text("Pluck.")
                        .font(.system(size: 76, weight: .black))
                        .tracking(-4.8)
                        .foregroundStyle(Color.onBand)
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.pluckYellow)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.bandChip))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .help("Close")
                }
                Text("Select text anywhere.\nIt's already copied.")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.onBand)
                    .padding(.top, 4)
                HStack(spacing: 8) {
                    linkButton("GitHub", url: ProjectLinks.repo)
                    linkButton("Feedback", url: ProjectLinks.feedback)
                    linkButton("Privacy", url: ProjectLinks.privacy)
                }
                .padding(.top, 22)
                Spacer(minLength: 0)
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.band)

            HStack {
                Text(version).textSelection(.enabled)
                Spacer()
                Text("© 2026 Dan Leach")
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.white.opacity(0.7))
            .padding(.horizontal, 26)
            .frame(height: 40)
            .background(Color.pluckInk)
        }
        .frame(width: 340, height: 300)
        // Drag anywhere but the buttons to move the card.
        .gesture(WindowDragGesture())
    }

    private func linkButton(_ title: String, url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .font(.system(size: 13, weight: .heavy))
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Capsule().fill(Color.action))
                .foregroundStyle(Color.onAction)
        }
        .buttonStyle(.plain)
        .help(url.absoluteString)
    }
}

enum ProjectLinks {
    static let repo = URL(string: "https://github.com/danleach-glitch/Pluck")!
    static let feedback = URL(string: "https://github.com/danleach-glitch/Pluck/issues/new/choose")!
    static let privacy = URL(string: "https://github.com/danleach-glitch/Pluck/blob/main/PRIVACY.md")!
}
