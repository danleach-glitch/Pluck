#if Sparkle
import Combine
import Sparkle

/// Update checks through Sparkle. Nothing is checked until the user agrees:
/// Sparkle asks on the second launch, and Settings has the switch.
/// The only request is for appcast.xml on GitHub; no copied text is ever sent.
@MainActor
final class Updates: ObservableObject {
    private let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    @Published var automaticChecks: Bool {
        didSet {
            if automaticChecks != controller.updater.automaticallyChecksForUpdates {
                controller.updater.automaticallyChecksForUpdates = automaticChecks
            }
        }
    }
    @Published private(set) var canCheck = false
    private var bag: Set<AnyCancellable> = []

    init() {
        automaticChecks = controller.updater.automaticallyChecksForUpdates
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.canCheck = $0 }
            .store(in: &bag)
        controller.updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: RunLoop.main)
            .sink { [weak self] value in
                if self?.automaticChecks != value { self?.automaticChecks = value }
            }
            .store(in: &bag)
    }

    func checkNow() { controller.checkForUpdates(nil) }
}
#else
import Combine

/// The App Store build has no updater of its own; the App Store updates it.
@MainActor
final class Updates: ObservableObject {}
#endif
