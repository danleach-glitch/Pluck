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

extension Color {
    static let pluckYellow = Color(red: 1, green: 0.847, blue: 0.29)
    static let pluckInk = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1, green: 0.847, blue: 0.29, alpha: 1)
        : UIColor(red: 0.106, green: 0.11, blue: 0.133, alpha: 1) })
}
