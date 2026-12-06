import UIKit
import UniformTypeIdentifiers

/// "Save to Pluck" in the share sheet. Saves the shared text, link or image to
/// the inbox, sealed; the app adds it to the history the next time it opens.
final class ShareViewController: UIViewController {
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        label.text = "Saving to Pluck…"
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        label.backgroundColor = .secondarySystemBackground
        label.layer.cornerRadius = 14
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            label.widthAnchor.constraint(equalToConstant: 220),
            label.heightAnchor.constraint(equalToConstant: 64),
        ])
        Task { await save() }
    }

    private func save() async {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        var item = PhoneStorage.InboxItem(date: Date())
        item.source = "Share"
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier),
               let data = try? await provider.loadData(UTType.image) {
                item.imageData = data
                break
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                item.text = url.absoluteString
                break
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
               let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String {
                item.text = text
                break
            }
        }
        var saved = false
        if item.text != nil || item.imageData != nil {
            do {
                try PhoneStorage().addToInbox(item)
                saved = true
            } catch {
                NSLog("Pluck share: couldn't save: \(error)")
            }
        }
        label.text = saved ? "Saved to Pluck" : "Nothing to save"
        try? await Task.sleep(for: .seconds(0.7))
        extensionContext?.completeRequest(returningItems: nil)
    }
}

private extension NSItemProvider {
    func loadData(_ type: UTType) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            _ = loadDataRepresentation(for: type) { data, error in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown)) }
            }
        }
    }
}
