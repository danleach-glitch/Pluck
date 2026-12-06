import PluckCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Pluck keyboard: your history in any app. Tap a copy to type it.
/// Reading the history (in the app group) needs Allow Full Access; without it
/// the keyboard says how to turn it on.
final class KeyboardViewController: UIInputViewController {
    private let model = KeyboardModel()
    private var heightConstraint: NSLayoutConstraint?

    override func viewDidLoad() {
        super.viewDidLoad()
        model.actions = .init(
            insert: { [weak self] in self?.textDocumentProxy.insertText($0) },
            deleteBackward: { [weak self] in self?.textDocumentProxy.deleteBackward() },
            deleteWord: { [weak self] in self?.deleteWordBackward() },
            nextKeyboard: { [weak self] in self?.advanceToNextInputMode() })
        let host = UIHostingController(rootView: KeyboardView(model: model))
        host.view.backgroundColor = .clear
        // The keyboard has no safe area to keep clear of; without this, a grey
        // band appeared above the header.
        host.safeAreaRegions = []
        // A fixed height: SwiftUI's preferred size mustn't grow the keyboard.
        host.sizingOptions = []
        host.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        host.didMove(toParent: self)
        let height = view.heightAnchor.constraint(equalToConstant: 290)
        height.priority = .defaultHigh
        height.isActive = true
        heightConstraint = height
    }

    /// Deletes back to the start of the previous word, and the spaces before it.
    private func deleteWordBackward() {
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        guard !before.isEmpty else { return textDocumentProxy.deleteBackward() }
        var count = 0
        var sawWord = false
        for ch in before.reversed() {
            if ch.isWhitespace || ch.isNewline {
                if sawWord { break }
            } else {
                sawWord = true
            }
            count += 1
        }
        for _ in 0..<max(count, 1) { textDocumentProxy.deleteBackward() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.showsGlobe = needsInputModeSwitchKey
        model.reload(fullAccess: hasFullAccess)
        KeyboardStatus.note(fullAccess: hasFullAccess)
    }
}
