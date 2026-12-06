import SwiftUI

/// About, pushed from Settings: the app icon and version, what Pluck promises,
/// then grouped links like the rest of Settings.
struct AboutScreen: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "Version \(short) (\(build))"
    }

    var body: some View {
        VStack(spacing: 0) {
        header
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity)
            .background(Color.band.ignoresSafeArea(edges: .top))
        Form {
            Group {

            Section {
                LinkRow(symbol: "bubble.left.fill", tint: .blue, title: "Send Feedback",
                        caption: "Report a bug or suggest an idea", url: AboutLinks.feedback)
                LinkRow(symbol: "star.fill", tint: .orange, title: "Rate Pluck", url: AboutLinks.review)
                ShareLink(item: AboutLinks.appStore,
                          message: Text("Pluck keeps everything you copy, on your Mac, iPhone and iPad.")) {
                    TileRow(symbol: "square.and.arrow.up", tint: .green, title: "Share Pluck") { EmptyView() }
                }
                .foregroundStyle(.primary)
            }

            Section {
                LinkRow(symbol: "chevron.left.forwardslash.chevron.right", tint: Color(white: 0.16), title: "Source Code",
                        caption: "Open source on GitHub", url: AboutLinks.repo)
                LinkRow(symbol: "hand.raised.fill", tint: .indigo, title: "Privacy Policy",
                        caption: "Pluck collects no data", url: AboutLinks.privacy)
            } footer: {
                Text("Made by Dan Leach · © 2026")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
            }
            }
            // Flat rows, like the history list: white by day, black by night.
            .listRowBackground(Color.flat)
        }
        .scrollContentBackground(.hidden)
        }
        .background(Color.flat)
    }

    /// The poster card from the website: a big "Pluck" on yellow (black at night).
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Pluck")
                    .font(.system(size: 72, weight: .black))
                    .tracking(-4.6)
                    .foregroundStyle(Color.onBand)
                Spacer()
                Image("Logo")
                    .resizable()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.top, 8)
            }
            Text("Everything you copy, kept for you.")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.onBand)
                .padding(.top, 2)
            HStack(spacing: 6) {
                promise("Free")
                promise("No account")
                promise("No tracking")
            }
            .padding(.top, 16)
            Text(version)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.onBand.opacity(0.6))
                .textSelection(.enabled)
                .padding(.top, 14)
        }
    }

    private func promise(_ text: String) -> some View {
        Label(text, systemImage: "checkmark")
            .font(.system(size: 13, weight: .heavy))
            .labelStyle(PromiseLabelStyle())
            .padding(.horizontal, 11).frame(height: 30)
            .background(Capsule().fill(Color.bandChip))
            .foregroundStyle(Color.pluckYellow)
    }
}

private struct PromiseLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 10, weight: .heavy))
            configuration.title
        }
    }
}

/// A Settings row that opens a web page.
private struct LinkRow: View {
    let symbol: String
    let tint: Color
    let title: String
    var caption: String? = nil
    let url: URL

    var body: some View {
        Link(destination: url) {
            TileRow(symbol: symbol, tint: tint, title: title, caption: caption) {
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
