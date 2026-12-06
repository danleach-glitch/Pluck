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
        // Paper: a big "Pluck.", the line with a highlighter stroke, links as words.
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                PaperWordmark(size: 46)
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.primary.opacity(0.07)))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("Close")
            }
            HStack(spacing: 4) {
                Text("Select text anywhere.")
                PaperFilterLabel(title: "It’s already copied.", on: true, size: 15)
                    .fontWeight(.regular)
            }
            .font(.system(size: 15))
            .padding(.top, 10)
            Rectangle().fill(Color.paperLine).frame(height: 1).padding(.top, 20)
            HStack(spacing: 18) {
                link("GitHub", ProjectLinks.repo)
                link("Feedback", ProjectLinks.feedback)
                link("Privacy", ProjectLinks.privacy)
            }
            .padding(.top, 12)
            Spacer(minLength: 0)
            HStack {
                Text(version).textSelection(.enabled)
                Spacer()
                Text("© 2026 Dan Leach")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 28)
        .padding(.top, 26)
        .padding(.bottom, 18)
        .frame(width: 340, height: 230, alignment: .topLeading)
        .background(Color.flat)
        // Drag anywhere but the buttons to move the card.
        .gesture(WindowDragGesture())
    }

    private func link(_ title: String, _ url: URL) -> some View {
        Link(destination: url) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.primary)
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
