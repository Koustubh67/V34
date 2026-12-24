import SwiftUI
import FirebaseCore
import FirebaseDatabase

@main
struct AVlTConnectApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var dependencies: AppDependencies

    init() {
        #if DEBUG
        if DemoMode.isActive {
            if DemoMode.isFreshStart {
                // As on a first install: the introduction shows and nothing typed earlier is kept.
                AppPreferences.resetAll()
                UserDefaults.standard.removeObject(forKey: LaunchFlow.onboardingKey)
            }
            let demo = AppDependencies.inMemory()
            if !DemoMode.startsEmpty { DemoMode.seed(demo.store) }
            _dependencies = State(initialValue: demo)
            return
        }
        #endif
        if AppDependencies.isRunningTests {
            _dependencies = State(initialValue: .inMemory())
        } else {
            FirebaseApp.configure()
            // Must be set before any other Realtime Database call.
            Database.database().isPersistenceEnabled = true
            _dependencies = State(initialValue: .live())
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(dependencies)
                .task { await dependencies.store.start() }
        }
    }
}

/// UIKit appearance proxies must be configured after launch begins. Touching them
/// from `App.init` runs before UIKit is ready and drops the asset-catalog accent color.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Theme.configureAppearance()
        return true
    }
}
