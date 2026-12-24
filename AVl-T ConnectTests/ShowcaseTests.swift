import XCTest
@testable import AVlTConnect

/// The company page after the splash: its address, its link rules, and the launch sequence.
@MainActor
final class ShowcaseTests: XCTestCase {
    private let site = ShowcaseLink(address: "https://www.company.com/welcome")!

    // MARK: Address

    func testOnlyHTTPSLinksWithAHostCount() {
        XCTAssertNotNil(ShowcaseLink(address: "https://company.com"))
        XCTAssertNotNil(ShowcaseLink(address: "  https://company.com/page?x=1 \n"))
        XCTAssertNotNil(ShowcaseLink(address: "HTTPS://Company.com"))
        XCTAssertNil(ShowcaseLink(address: "http://company.com"))
        XCTAssertNil(ShowcaseLink(address: "company.com"))
        XCTAssertNil(ShowcaseLink(address: "https://"))
        XCTAssertNil(ShowcaseLink(address: "ftp://company.com"))
        XCTAssertNil(ShowcaseLink(address: ""))
        XCTAssertNil(ShowcaseLink(address: nil))
    }

    func testSiteIgnoresWWWAndCase() {
        XCTAssertEqual(site.site, "company.com")
        XCTAssertEqual(ShowcaseLink(address: "https://Shop.Company.com")?.site, "shop.company.com")
    }

    // MARK: Database record

    func testRecordReadsLinkAndLive() {
        let record = ShowcaseRecord(databaseValue: ["link": "https://company.com", "live": true])
        XCTAssertEqual(record, ShowcaseRecord(link: "https://company.com", live: true))
        XCTAssertEqual(record?.page?.start.absoluteString, "https://company.com")
    }

    func testLiveIsOptionalAndDefaultsToOn() {
        XCTAssertNotNil(ShowcaseRecord(databaseValue: ["link": "https://company.com"])?.page)
    }

    func testLiveFalseHidesThePage() {
        XCTAssertNil(ShowcaseRecord(databaseValue: ["link": "https://company.com", "live": false])?.page)
        XCTAssertNil(ShowcaseRecord(databaseValue: ["link": "https://company.com", "live": "false"])?.page)
        XCTAssertNil(ShowcaseRecord(databaseValue: ["link": "https://company.com", "live": NSNumber(value: false)])?.page)
    }

    func testMissingOrBadRecordGivesNoPage() {
        XCTAssertNil(ShowcaseRecord(databaseValue: nil))
        XCTAssertNil(ShowcaseRecord(databaseValue: NSNull()))
        XCTAssertNil(ShowcaseRecord(databaseValue: "https://company.com"))
        XCTAssertNil(ShowcaseRecord(databaseValue: ["live": true])?.page)
        XCTAssertNil(ShowcaseRecord(databaseValue: ["link": "http://company.com"])?.page)
        XCTAssertNil(ShowcaseRecord(databaseValue: ["link": 42])?.page)
    }

    // MARK: Link rules

    private func route(_ address: String, mainFrame: Bool = true, tapped: Bool = true,
                       showing: String? = nil) -> ShowcaseRoute {
        site.route(for: URL(string: address)!, mainFrame: mainFrame, tapped: tapped, showingSite: showing)
    }

    func testTheSiteAndItsSubdomainsStayInThePage() {
        XCTAssertEqual(route("https://company.com/about"), .open)
        XCTAssertEqual(route("https://www.company.com/contact"), .open)
        XCTAssertEqual(route("https://blog.company.com/post"), .open)
    }

    func testTappedLinksToOtherSitesOpenOutside() {
        XCTAssertEqual(route("https://instagram.com/company"), .handOff)
        XCTAssertEqual(route("https://notcompany.com"), .handOff)
        XCTAssertEqual(route("https://company.com.evil.io"), .handOff)
    }

    func testTheSiteSendingThePageElsewhereStaysInThePage() {
        // A redirect, or the page's script, is not a tap.
        XCTAssertEqual(route("https://company-new.com/home", tapped: false), .open)
        // Once there, that site's own links stay too.
        XCTAssertEqual(route("https://company-new.com/about", showing: "company-new.com"), .open)
        XCTAssertEqual(route("https://other.com", showing: "company-new.com"), .handOff)
    }

    func testEmbeddedFramesLoadFromAnySecureSite() {
        XCTAssertEqual(route("https://youtube.com/embed/x", mainFrame: false), .open)
        XCTAssertEqual(route("http://insecure.com/embed", mainFrame: false), .drop)
        XCTAssertEqual(route("whatsapp://send", mainFrame: false), .drop)
    }

    func testPlainHTTPOpensOutsideOnlyWhenTapped() {
        XCTAssertEqual(route("http://company.com/old"), .handOff)
        XCTAssertEqual(route("http://company.com/old", tapped: false), .drop)
    }

    func testContactLinksAlwaysOpenOutsideButOtherAppsOnlyOnATap() {
        XCTAssertEqual(route("mailto:hello@company.com", tapped: false), .handOff)
        XCTAssertEqual(route("tel:+15551234567", tapped: false), .handOff)
        XCTAssertEqual(route("itms-apps://apps.apple.com/app/id1", tapped: true), .handOff)
        XCTAssertEqual(route("itms-apps://apps.apple.com/app/id1", tapped: false), .drop)
    }

    func testScriptsFilesAndBlankPages() {
        XCTAssertEqual(route("javascript:alert(1)"), .drop)
        XCTAssertEqual(route("file:///etc/hosts"), .drop)
        XCTAssertEqual(route("about:blank", tapped: false), .open)
    }

    // MARK: First page

    func testFirstPageLoadedIsReportedOnce() {
        let model = ShowcaseBrowserModel(link: site)
        var reports: [Bool] = []
        model.onFirstLoad = { reports.append($0) }

        XCTAssertTrue(model.shouldShow(status: 200))
        model.pageCommitted()
        model.pageFinished()
        model.pageFinished()

        XCTAssertEqual(reports, [true])
        XCTAssertTrue(model.hasContent)
    }

    func testNoAnswerForTheFirstPageMeansNoPage() {
        let model = ShowcaseBrowserModel(link: site)
        var reports: [Bool] = []
        model.onFirstLoad = { reports.append($0) }

        model.pageFailed(URLError(.notConnectedToInternet))

        XCTAssertEqual(reports, [false])
    }

    func testFirstPageGoneOrSiteDownMeansNoPage() {
        for status in [404, 410, 500, 502, 503] {
            let model = ShowcaseBrowserModel(link: site)
            var reports: [Bool] = []
            model.onFirstLoad = { reports.append($0) }
            XCTAssertFalse(model.shouldShow(status: status), "\(status)")
            XCTAssertEqual(reports, [false], "\(status)")
        }
    }

    func testOtherFirstPageAnswersAreShown() {
        // 403 may be a bot check that finishes by itself, so the site's page is shown.
        for status in [200, 204, 301, 401, 403] {
            XCTAssertTrue(ShowcaseBrowserModel(link: site).shouldShow(status: status), "\(status)")
        }
    }

    func testAReplacedLoadIsNotAFailure() {
        let model = ShowcaseBrowserModel(link: site)
        var reports: [Bool] = []
        model.onFirstLoad = { reports.append($0) }

        model.pageFailed(URLError(.cancelled))

        XCTAssertTrue(reports.isEmpty)
    }

    func testOnceThePageIsUpLaterProblemsKeepIt() {
        let model = ShowcaseBrowserModel(link: site)
        var reports: [Bool] = []
        model.onFirstLoad = { reports.append($0) }
        model.pageCommitted()
        model.pageFinished()

        XCTAssertTrue(model.shouldShow(status: 404))
        XCTAssertTrue(model.shouldShow(status: 503))
        model.pageFailed(URLError(.timedOut))

        XCTAssertEqual(reports, [true])
        XCTAssertNotNil(model.loadProblem)

        model.pageCommitted()
        XCTAssertNil(model.loadProblem)
    }

    func testALinkOpenedOutsideIsNotAProblem() {
        let model = ShowcaseBrowserModel(link: site)
        model.pageCommitted()

        model.pageFailed(NSError(domain: "WebKitErrorDomain", code: 102))

        XCTAssertNil(model.loadProblem)
    }

    func testCommandsReachTheWebView() {
        let model = ShowcaseBrowserModel(link: site)
        var commands: [ShowcaseBrowserModel.Command] = []
        model.perform = { commands.append($0) }

        model.run(.back)
        model.retry()

        XCTAssertEqual(commands, [.back, .reload])
    }

    func testRetryOpensThePageThatFailed() {
        let model = ShowcaseBrowserModel(link: site)
        var commands: [ShowcaseBrowserModel.Command] = []
        model.perform = { commands.append($0) }
        model.pageCommitted()
        let failed = URL(string: "https://company.com/slow")!

        model.pageFailed(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut,
                                 userInfo: [NSURLErrorFailingURLErrorKey: failed]))
        model.retry()

        XCTAssertEqual(commands, [.open(failed)])
        XCTAssertNil(model.loadProblem)
    }

    // MARK: Launch sequence

    private typealias Progress = LaunchGateModel.Progress

    func testSplashStaysForItsMinimumTime() {
        var progress = Progress()
        progress.lookup = .nothing
        XCTAssertEqual(progress.stage(after: .splash), .splash)
        progress.splashTimeUp = true
        XCTAssertEqual(progress.stage(after: .splash), .app)
    }

    func testSplashWaitsForTheLookup() {
        var progress = Progress()
        progress.splashTimeUp = true
        XCTAssertEqual(progress.stage(after: .splash), .splash)
    }

    func testLoadedPageShowsAfterTheSplash() {
        var progress = Progress(splashTimeUp: true, lookup: .found, page: .loading)
        XCTAssertEqual(progress.stage(after: .splash), .splash)
        progress.page = .loaded
        XCTAssertEqual(progress.stage(after: .splash), .showcase)
    }

    func testSlowPageShowsWhenItsTimeIsUp() {
        let progress = Progress(splashTimeUp: true, lookup: .found, page: .loading, pageTimeUp: true)
        XCTAssertEqual(progress.stage(after: .splash), .showcase)
    }

    func testFailedPageGoesStraightToTheApp() {
        let progress = Progress(splashTimeUp: true, lookup: .found, page: .failed)
        XCTAssertEqual(progress.stage(after: .splash), .app)
        XCTAssertEqual(progress.stage(after: .showcase), .app)
    }

    func testTheAppIsFinal() {
        let progress = Progress(splashTimeUp: true, lookup: .found, page: .loaded)
        XCTAssertEqual(progress.stage(after: .app), .app)
    }

    private let quick = LaunchGateModel.Timing(minimumSplash: .milliseconds(50),
                                               lookupLimit: .milliseconds(400),
                                               pageLimit: .seconds(5))

    private func wait(for gate: LaunchGateModel, toReach stage: LaunchGateModel.Stage,
                      within seconds: Double = 3, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = Date().addingTimeInterval(seconds)
        while gate.stage != stage, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(gate.stage, stage, file: file, line: line)
    }

    func testWithoutAPageTheAppOpensAfterTheSplash() async {
        let gate = LaunchGateModel(timing: quick)
        gate.start(lookup: FixedShowcaseLookup(nil))
        await wait(for: gate, toReach: .app)
        XCTAssertNil(gate.browser)
    }

    func testWithoutFirebaseTheAppOpensAfterTheSplash() async {
        let gate = LaunchGateModel(timing: quick)
        gate.start(lookup: nil)
        await wait(for: gate, toReach: .app)
    }

    func testASlowLookupIsNotWaitedFor() async {
        let gate = LaunchGateModel(timing: quick)
        gate.start(lookup: NeverAnswers())
        await wait(for: gate, toReach: .app)
    }

    func testFoundPageLoadsUnderTheSplashThenShowsUntilContinue() async throws {
        let gate = LaunchGateModel(timing: quick)
        gate.start(lookup: FixedShowcaseLookup(site))

        let deadline = Date().addingTimeInterval(3)
        while gate.browser == nil, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        let browser = try XCTUnwrap(gate.browser)
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(gate.stage, .splash, "the page hasn't loaded yet")

        browser.pageCommitted()
        browser.pageFinished()
        await wait(for: gate, toReach: .showcase)

        gate.continueToApp()
        XCTAssertEqual(gate.stage, .app)
        XCTAssertNil(gate.browser)
    }

    func testAPageThatCantLoadSkipsToTheApp() async throws {
        let gate = LaunchGateModel(timing: quick)
        gate.start(lookup: FixedShowcaseLookup(site))
        let deadline = Date().addingTimeInterval(3)
        while gate.browser == nil, Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }

        try XCTUnwrap(gate.browser).pageFailed(URLError(.cannotFindHost))
        XCTAssertNil(gate.browser, "dropped at once, so it can't show through the fading splash")

        await wait(for: gate, toReach: .app)
    }

    func testSkippingTheIntroStartsInTheApp() {
        let gate = LaunchGateModel(stage: .app, timing: quick)
        gate.start(lookup: FixedShowcaseLookup(site))
        XCTAssertEqual(gate.stage, .app)
        XCTAssertNil(gate.browser)
    }
}

/// A lookup that never answers, like Firebase with no network on a first launch.
@MainActor
private final class NeverAnswers: ShowcaseLookup {
    func currentLink() async -> ShowcaseLink? {
        try? await Task.sleep(for: .seconds(60))
        return nil
    }
}
