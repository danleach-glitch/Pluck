import SwiftUI

/// About, pushed from Settings: "Pluck.", what Pluck promises, then links.
struct AboutScreen: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        // Paper, like the Mac's About: a big "Pluck.", the line with a highlighter
        // stroke, then plain rows between hairlines.
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PaperWordmark(size: 64)
                PaperFilterLabel(title: "Everything you copy, kept for you.", on: true, size: 18)
                    .fontWeight(.regular)
                    .padding(.top, 6)
                Text("Free · No account · No tracking")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(.top, 10)

                VStack(spacing: 22) {
                    SettingsGroup {
                        LinkRow(symbol: "bubble.left", title: "Send feedback",
                                caption: "Report a bug or suggest an idea", url: AboutLinks.feedback)
                        LinkRow(symbol: "star", title: "Rate Pluck", url: AboutLinks.review)
                        ShareLink(item: AboutLinks.appStore,
                                  message: Text("Pluck keeps everything you copy, on your Mac, iPhone and iPad.")) {
                            TileRow(symbol: "square.and.arrow.up", tint: .clear, title: "Share Pluck") { EmptyView() }
                        }
                        .foregroundStyle(.primary)
                    }
                    SettingsGroup {
                        LinkRow(symbol: "chevron.left.forwardslash.chevron.right", title: "Source code",
                                caption: "Open source on GitHub", url: AboutLinks.repo)
                        LinkRow(symbol: "hand.raised", title: "Privacy policy",
                                caption: "Pluck collects no data", url: AboutLinks.privacy)
                    }
                }
                .padding(.top, 26)

                HStack {
                    Text(version).textSelection(.enabled)
                    Spacer()
                    Text("© 2026 Dan Leach")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 20)
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, 30)
            .frame(maxWidth: Layout.columnWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color.flat)
    }
}

/// A Settings row that opens a web page.
private struct LinkRow: View {
    let symbol: String
    let title: String
    var caption: String? = nil
    let url: URL

    var body: some View {
        Link(destination: url) {
            TileRow(symbol: symbol, tint: .clear, title: title, caption: caption) {
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .foregroundStyle(.primary)
    }
}

enum AboutLinks {
    static let repo = URL(string: "https://github.com/danleach-glitch/Pluck")!
    static let feedback = URL(string: "https://github.com/danleach-glitch/Pluck/issues/new/choose")!
    static let privacy = URL(string: "https://github.com/danleach-glitch/Pluck/blob/main/PRIVACY.md")!
    static let appStore = URL(string: "https://apps.apple.com/app/id6843639316")!
    static let review = URL(string: "https://apps.apple.com/app/id6843639316?action=write-review")!
}
