import Foundation
import Observation

/// Composition root: builds the services once and hands them to ViewModels.
@MainActor
@Observable
final class AppDependencies {
    let store: ProjectStore
    let engine = PaintCalculatorEngine()
    let visualizer: any WallVisualizingProtocol
    let exporter = ExportService()
    let advisor: any ColorAdvising
    /// Whether, and which, company page shows after the splash. nil without Firebase: no page.
    let showcaseLookup: (any ShowcaseLookup)?

    var imageStore: LocalImageStore { store.imageStore }

    init(
        store: ProjectStore,
        visualizer: any WallVisualizingProtocol,
        advisor: any ColorAdvising = LocalColorAdvisor(),
        showcaseLookup: (any ShowcaseLookup)? = nil
    ) {
        self.store = store
        self.visualizer = visualizer
        self.advisor = advisor
        self.showcaseLookup = showcaseLookup
    }

    /// Unit tests (hosted in the app), or UI tests launching it with `--ui-testing`: in memory, no Firebase.
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.arguments.contains("--ui-testing")
    }

    /// Firebase-backed dependencies. Call after `FirebaseApp.configure()`.
    static func live() -> AppDependencies {
        let auth = AuthService()
        return AppDependencies(
            store: ProjectStore(
                repository: RealtimeDatabaseRepository(),
                auth: auth,
                imageStore: LocalImageStore()
            ),
            visualizer: WallVisualizerService(),
            advisor: FallbackColorAdvisor(primary: RemoteColorAdvisor(auth: auth), fallback: LocalColorAdvisor()),
            showcaseLookup: FirebaseShowcaseLookup()
        )
    }

    /// In-memory dependencies for previews and tests.
    static func inMemory() -> AppDependencies {
        AppDependencies(
            store: ProjectStore(repository: nil, auth: nil, imageStore: LocalImageStore()),
            visualizer: WallVisualizerService()
        )
    }
}
