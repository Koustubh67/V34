import SwiftUI

enum AppRoute: Hashable {
    case project(String)
    case room(projectID: String, roomID: String)

    var projectID: String {
        switch self {
        case .project(let id): return id
        case .room(let projectID, _): return projectID
        }
    }
}

/// Decides what the user sees on launch: splash, then the company page when it's switched on
/// (`LaunchGateModel`), then first-run onboarding, then the tabs.
struct RootView: View {
    @Environment(AppDependencies.self) private var dependencies
    @AppStorage(LaunchFlow.onboardingKey) private var hasCompletedOnboarding = false
    @AppStorage(AppPreferences.appearanceKey) private var appearance = AppPreferences.defaultAppearance
    @State private var gate = LaunchGateModel(stage: LaunchFlow.skipsIntro ? .app : .splash)

    var body: some View {
        ZStack {
            Group {
                if LaunchFlow.skipsIntro || hasCompletedOnboarding {
                    MainTabView()
                        .transition(.opacity)
                } else {
                    OnboardingView(store: dependencies.store) {
                        withAnimation(.easeInOut(duration: 0.4)) { hasCompletedOnboarding = true }
                    }
                    .transition(.opacity)
                }
            }
            // VoiceOver stays on the screen in front until the app is revealed.
            .accessibilityHidden(gate.stage != .app)

            // Mounted as soon as a page is found, under the splash, so it loads before it shows.
            if gate.stage != .app, let browser = gate.browser {
                ShowcaseView(model: browser, onContinue: { gate.continueToApp() })
                    .accessibilityHidden(gate.stage == .splash)
                    .transition(.opacity)
                    .zIndex(1)
            }

            if gate.stage == .splash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .animation(.easeOut(duration: 0.45), value: gate.stage)
        // The splash (like the launch screen before it) and the company page are full screen;
        // the status bar comes back with the app.
        .statusBarHidden(gate.stage != .app)
        .preferredColorScheme(appearance == 1 ? .light : appearance == 2 ? .dark : nil)
        .task {
            gate.start(lookup: LaunchFlow.showcaseLookup(default: dependencies.showcaseLookup))
        }
    }
}

@MainActor
enum LaunchFlow {
    static let onboardingKey = "hasCompletedOnboarding"

    /// Debug only: `-colorRoom kitchen` previews colors in that room type.
    static var debugRoomKind: RoomKind {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-colorRoom"), i + 1 < args.count, let k = RoomKind(rawValue: args[i + 1]) { return k }
        #endif
        return .hall
    }

    /// Debug only: `-openPalette` expands the first palette box.
    static var debugOpenPalette: Set<String> {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-openPalette") { return ["Soft Neutrals"] }
        #endif
        return []
    }

    /// Debug only: `-tab 1` opens that tab, for screenshots.
    static var debugStartTab: Int {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-tab"), i + 1 < args.count, let n = Int(args[i + 1]) { return n }
        #endif
        return 0
    }

    /// Debug only: `-onboardingPage 2` opens onboarding on that page, for screenshots.
    static var debugStartPage: Int {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-onboardingPage"), i + 1 < args.count, let n = Int(args[i + 1]) { return n }
        #endif
        return 0
    }

    /// The company page's lookup. Debug only: `-showcaseLink https://…` shows that page after the
    /// splash without asking Firebase (works in demo mode with `-showIntro` too).
    static func showcaseLookup(default live: (any ShowcaseLookup)?) -> (any ShowcaseLookup)? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-showcaseLink"), i + 1 < args.count {
            return FixedShowcaseLookup(ShowcaseLink(address: args[i + 1]))
        }
        #endif
        return live
    }

    /// Demo mode, tests and `-skipOnboarding` go straight to the app (no splash, no company page).
    static var skipsIntro: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-showIntro") || DemoMode.isFreshStart { return false }
        if DemoMode.isActive { return true }
        #endif
        return AppDependencies.isRunningTests || ProcessInfo.processInfo.arguments.contains("-skipOnboarding")
    }
}

/// Projects, a color browser and settings, in a bottom tab bar.
struct MainTabView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var path: [AppRoute] = []
    @State private var tab = LaunchFlow.debugStartTab

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack(path: $path) {
                ProjectListView(dependencies: dependencies, path: $path)
                    .navigationDestination(for: AppRoute.self) { route in
                        switch route {
                        case .project(let id):
                            ProjectDetailView(dependencies: dependencies, projectID: id, path: $path)
                        case .room(let projectID, let roomID):
                            RoomEditorView(dependencies: dependencies, projectID: projectID, roomID: roomID,
                                           onSaved: roomSaved(route, path: $path),
                                           onDeleted: roomDeleted(route, path: $path))
                        }
                    }
            }
            .tabItem { Label("Projects", systemImage: "paintbrush.pointed.fill") }
            .tag(0)

            ColorsView(advisor: dependencies.advisor)
                .tabItem { Label("Colors", systemImage: "swatchpalette.fill") }
                .tag(1)

            SettingsView(store: dependencies.store, showsDone: false)
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(2)
        }
        // On iPad and large phones the content stays a comfortable column instead of stretching edge to edge.
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity)
        .background(Theme.canvas.ignoresSafeArea())
        #if DEBUG
        .onAppear {
            if path.isEmpty { path = DemoMode.initialPath }
        }
        #endif
    }

    /// Where "Save Room" leads. A quick estimate opens its room straight from the home screen, with
    /// no project screen beneath it, so saving moves on to its project (where the shopping list is),
    /// or back home if nothing was entered. Any other room goes back to its project.
    ///
    /// Reads the path through the binding when Save is tapped: `path` itself is stale inside
    /// `navigationDestination`.
    private func roomSaved(_ route: AppRoute, path: Binding<[AppRoute]>) -> () -> Void {
        let store = dependencies.store
        return {
            if path.wrappedValue == [route] {
                path.wrappedValue = store.isDraft(route.projectID) ? [] : [.project(route.projectID)]
            } else if path.wrappedValue.last == route {
                path.wrappedValue.removeLast()
            }
        }
    }

    /// After "Delete Room". A quick estimate is just that one room, so its project goes too,
    /// rather than leaving an empty project on the home screen.
    private func roomDeleted(_ route: AppRoute, path: Binding<[AppRoute]>) -> () -> Void {
        let store = dependencies.store
        return {
            if path.wrappedValue == [route] {
                store.deleteProject(id: route.projectID)
                path.wrappedValue = []
            } else if path.wrappedValue.last == route {
                path.wrappedValue.removeLast()
            }
        }
    }
}
