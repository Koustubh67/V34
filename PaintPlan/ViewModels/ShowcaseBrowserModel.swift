import Foundation
import Observation

/// State of the company page for its bars, and its rules for what loads.
///
/// The web view (`ShowcaseView`) reports what happens and runs the commands; this model never
/// touches WebKit, so it can be tested on its own.
///
/// How the first page is judged (it decides whether the page is shown at all):
/// - loads (even if the site's own error page for 403 etc.): **shown**;
/// - no answer at all (offline, unknown host, TLS, timeout), 404 / 410 (the address is gone), or
///   5xx (the site is down): **not shown**, the app opens instead (`onFirstLoad(false)`).
/// After that, every answer is shown, and a page that fails to load leaves the current one on
/// screen with a Retry banner.
@MainActor
@Observable
final class ShowcaseBrowserModel {
    enum Command: Equatable {
        case back, forward, home, reload, stop
        case open(URL)
    }

    let link: ShowcaseLink

    private(set) var pageTitle = ""
    /// The host of the page on screen, for the top bar.
    private(set) var host: String
    private(set) var progress = 0.0
    private(set) var isLoading = true
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    /// Something from the site is on screen, so the loading cover can go.
    private(set) var hasContent = false
    /// A later page couldn't load. The page on screen stays, with this message and Retry.
    private(set) var loadProblem: String?

    /// Called once: true when the first page has loaded, false when it couldn't (nothing to show).
    @ObservationIgnored var onFirstLoad: ((Bool) -> Void)?
    /// Set by the web view, which runs the commands.
    @ObservationIgnored var perform: ((Command) -> Void)?

    @ObservationIgnored private var firstLoadReported = false
    @ObservationIgnored private var showingSite: String?
    @ObservationIgnored private var failedURL: URL?

    init(link: ShowcaseLink) {
        self.link = link
        host = link.start.host() ?? link.site
    }

    // MARK: Commands

    func run(_ command: Command) {
        loadProblem = nil
        perform?(command)
    }

    /// Tries the page that failed again (Reload would only reload the one still on screen).
    func retry() {
        run(failedURL.map(Command.open) ?? .reload)
    }

    // MARK: Rules

    func route(for url: URL, mainFrame: Bool, tapped: Bool) -> ShowcaseRoute {
        link.route(for: url, mainFrame: mainFrame, tapped: tapped, showingSite: showingSite)
    }

    /// Whether to show the main page's answer, by HTTP status.
    func shouldShow(status: Int) -> Bool {
        guard !hasContent else { return true }
        let missingOrDown = status == 404 || status == 410 || (500...599).contains(status)
        if missingOrDown { reportFirstLoad(false) }
        return !missingOrDown
    }

    // MARK: Reports from the web view

    func update(title: String?, url: URL?, canGoBack: Bool, canGoForward: Bool, isLoading: Bool, progress: Double) {
        // Assign only real changes: progress reports arrive many times a second.
        if let title, title != pageTitle { pageTitle = title }
        if let url {
            if let host = url.host(), host != self.host { self.host = host }
            showingSite = ShowcaseLink.siteName(of: url)
        }
        if canGoBack != self.canGoBack { self.canGoBack = canGoBack }
        if canGoForward != self.canGoForward { self.canGoForward = canGoForward }
        if isLoading != self.isLoading { self.isLoading = isLoading }
        if abs(progress - self.progress) > 0.01 || progress == 1 { self.progress = progress }
    }

    func pageCommitted() {
        if !hasContent { hasContent = true }
        loadProblem = nil
        failedURL = nil
    }

    func pageFinished() {
        reportFirstLoad(true)
    }

    func pageFailed(_ error: Error) {
        let error = error as NSError
        // Replaced by another load (a redirect, a second tap): that one carries on.
        if error.domain == NSURLErrorDomain, error.code == NSURLErrorCancelled { return }
        guard hasContent else {
            reportFirstLoad(false)
            return
        }
        // Something is on screen, so the page stays whatever happens next.
        reportFirstLoad(true)
        // 102: stopped on purpose (the link opened outside the app). 204: a video took over.
        if error.domain == "WebKitErrorDomain", error.code == 102 || error.code == 204 { return }
        failedURL = error.userInfo[NSURLErrorFailingURLErrorKey] as? URL
        loadProblem = error.localizedDescription
    }

    private func reportFirstLoad(_ loaded: Bool) {
        guard !firstLoadReported else { return }
        firstLoadReported = true
        onFirstLoad?(loaded)
    }
}
