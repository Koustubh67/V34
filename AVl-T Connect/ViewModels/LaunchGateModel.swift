import Foundation
import Observation
import os

/// What launch shows: the splash (at least 3.5 seconds), then the company page when it's
/// switched on, then the app (onboarding on a first run).
///
/// While the splash is up, `ShowcaseLookup` is asked about the page and, if there is one, it
/// starts loading underneath. Once the minimum time is up, the splash lifts:
/// - to the **app** when there's no page (off, not set up, or no answer within `lookupLimit`), or
///   the page couldn't load (offline, site down, address gone);
/// - to the **page** when it has loaded, or is still loading at `pageLimit` (it then shows its own
///   loading indicator, and Continue is already there).
/// A page that fails before anything from the site was shown also goes on to the app, so there's
/// never an empty screen. Continue always does.
@MainActor
@Observable
final class LaunchGateModel {
    enum Stage: Equatable {
        case splash, showcase, app
    }

    struct Timing: Equatable, Sendable {
        /// The splash never lifts sooner.
        var minimumSplash: Duration
        /// No answer from Firebase by then: the app opens without the page.
        var lookupLimit: Duration
        /// The page still loading by then: it shows anyway, with its loading indicator.
        var pageLimit: Duration

        static let standard = Timing(minimumSplash: .seconds(3.5), lookupLimit: .seconds(6), pageLimit: .seconds(9))
    }

    /// Everything known so far, as plain values. `stage(after:)` turns it into the stage to show.
    struct Progress: Equatable {
        enum Lookup: Equatable { case waiting, found, nothing }
        enum Page: Equatable { case loading, loaded, failed }

        var splashTimeUp = false
        var lookup = Lookup.waiting
        var page = Page.loading
        var pageTimeUp = false

        func stage(after current: Stage) -> Stage {
            switch current {
            case .app:
                return .app
            case .showcase:
                return page == .failed ? .app : .showcase
            case .splash:
                guard splashTimeUp else { return .splash }
                switch lookup {
                case .waiting: return .splash
                case .nothing: return .app
                case .found:
                    switch page {
                    case .loaded: return .showcase
                    case .failed: return .app
                    case .loading: return pageTimeUp ? .showcase : .splash
                    }
                }
            }
        }
    }

    private(set) var stage: Stage
    /// The company page, once one is found. It's on screen (under the splash) from then on, so it
    /// can load before it's revealed.
    private(set) var browser: ShowcaseBrowserModel?

    @ObservationIgnored private let timing: Timing
    @ObservationIgnored private var progress = Progress()
    @ObservationIgnored private var started = false
    /// Launch timings, in Console.app under category "Showcase".
    @ObservationIgnored private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "AVlTConnect", category: "Showcase")
    @ObservationIgnored private let startTime = ContinuousClock.now

    private var elapsed: String {
        let seconds = (ContinuousClock.now - startTime) / .milliseconds(1) / 1000
        return String(format: "%.2f s", seconds)
    }

    /// - Parameter stage: `.app` skips the splash and the page (demo mode, tests, `-skipOnboarding`).
    init(stage: Stage = .splash, timing: Timing = .standard) {
        self.stage = stage
        self.timing = timing
    }

    /// Starts the clocks and the lookup. Only the first call does anything.
    /// - Parameter lookup: nil when there's no Firebase (demo mode, tests): no page.
    func start(lookup: (any ShowcaseLookup)?) {
        guard !started, stage == .splash else { return }
        started = true
        #if DEBUG
        // `-holdSplash` keeps the splash up, for screenshots.
        if ProcessInfo.processInfo.arguments.contains("-holdSplash") { return }
        #endif
        let timing = timing
        Task {
            try? await Task.sleep(for: timing.minimumSplash)
            self.change { $0.splashTimeUp = true }
        }
        Task {
            try? await Task.sleep(for: timing.lookupLimit)
            self.change { if $0.lookup == .waiting { $0.lookup = .nothing } }
        }
        Task {
            try? await Task.sleep(for: timing.pageLimit)
            self.change { $0.pageTimeUp = true }
        }
        Task {
            // Firebase calls can't be cancelled. An answer after `lookupLimit` is ignored.
            let link = await lookup?.currentLink()
            self.found(link)
        }
    }

    /// Continue: on to the app.
    func continueToApp() {
        stage = .app
        browser = nil
    }

    private func found(_ link: ShowcaseLink?) {
        guard progress.lookup == .waiting else {
            log.info("Lookup answered after its time limit (\(self.elapsed, privacy: .public)), ignored")
            return
        }
        guard let link else {
            log.info("No company page (lookup answered in \(self.elapsed, privacy: .public))")
            change { $0.lookup = .nothing }
            return
        }
        log.info("Company page \(link.start.absoluteString, privacy: .public) (lookup answered in \(self.elapsed, privacy: .public))")
        let browser = ShowcaseBrowserModel(link: link)
        browser.onFirstLoad = { [weak self] loaded in
            guard let self else { return }
            log.info("First page \(loaded ? "loaded" : "couldn't load", privacy: .public) at \(self.elapsed, privacy: .public)")
            change { $0.page = loaded ? .loaded : .failed }
        }
        self.browser = browser
        change { $0.lookup = .found }
    }

    private func change(_ update: (inout Progress) -> Void) {
        update(&progress)
        // A page that couldn't load is never shown. Drop it now, while the splash still covers it,
        // so it doesn't show through as the splash fades out.
        if progress.page == .failed, stage == .splash { browser = nil }
        let next = progress.stage(after: stage)
        guard next != stage else { return }
        log.info("Launch: \(String(describing: self.stage), privacy: .public) → \(String(describing: next), privacy: .public) at \(self.elapsed, privacy: .public)")
        stage = next
        if next == .app { browser = nil }
    }
}
