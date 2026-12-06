import SwiftUI
import UIKit

@main
struct PluckApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = PhoneStore.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HistoryScreen(store: store)
                .tint(Color.pluckInk)
                #if DEBUG
                .overlay(alignment: .bottom) { KeyboardPreview() }
                #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.becameActive() }
        }
    }
}

/// Registers for the silent pushes iCloud sends when another device changes the history.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        application.registerForRemoteNotifications()
        return true
    }
}

#if DEBUG
/// The keyboard extension's view at the bottom of the app, for screenshots:
/// run with -PluckKeyboardPreview.
private struct KeyboardPreview: View {
    @StateObject private var model = KeyboardModel()

    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("-PluckKeyboardPreview") {
            KeyboardView(model: model)
                .frame(height: 290)
                .background(Color(uiColor: .systemGray5).ignoresSafeArea())
                .onAppear { model.reload(fullAccess: true) }
        }
    }
}
#endif
