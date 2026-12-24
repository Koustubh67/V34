import XCTest

/// The launch sequence: splash (at least 3.5 s), the company page with Continue, then the app.
/// Uses demo data and `-showcaseLink` (Debug builds), so Firebase isn't involved; the page itself
/// is loaded from the internet.
///
/// The page loads under the splash and the app sits under both, so their buttons are in the element
/// tree before they're on screen. Checks therefore start once the splash has left the tree. (Not
/// `isHittable`: a simulator account prompt makes everything unhittable while it's up.) Times are
/// measured from before `launch()`.
final class ShowcaseUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testPageShowsAfterTheSplashAndContinueOpensTheApp() {
        let started = Date()
        let app = launch(page: "https://example.com/")

        XCTAssertTrue(splashEnds(in: app, within: 15))
        let shownAfter = Date().timeIntervalSince(started)
        print("Company page shown \(shownAfter) s after launch")
        XCTAssertGreaterThanOrEqual(shownAfter, 3.5, "the splash stays at least 3.5 s")

        let continueButton = app.buttons["showcase.continue"]
        XCTAssertTrue(continueButton.exists, "the page should show after the splash")
        XCTAssertTrue(app.buttons["showcase.home"].exists)
        snap("showcase-page")

        continueButton.tap()

        XCTAssertTrue(continueButton.waitForNonExistence(timeout: 3), "Continue should close the page")
        XCTAssertTrue(appIsThere(app), "Continue should open the app")
    }

    func testAPageThatCantOpenGoesStraightToTheApp() {
        // `.invalid` never resolves, like a site that's down.
        let started = Date()
        let app = launch(page: "https://avl-t-connect-showcase.invalid/")

        XCTAssertTrue(splashEnds(in: app, within: 15))
        print("Unreachable page: app shown \(Date().timeIntervalSince(started)) s after launch")
        XCTAssertFalse(app.buttons["showcase.continue"].exists, "the page never shows")
        XCTAssertTrue(appIsThere(app))
    }

    func testWithoutAPageTheSplashLeadsToTheApp() {
        let started = Date()
        let app = launch(page: nil)

        XCTAssertTrue(splashEnds(in: app, within: 12))
        let shownAfter = Date().timeIntervalSince(started)
        print("No page: app shown \(shownAfter) s after launch")
        XCTAssertGreaterThanOrEqual(shownAfter, 3.5, "the splash stays at least 3.5 s")
        XCTAssertFalse(app.buttons["showcase.continue"].exists)
        XCTAssertTrue(appIsThere(app))
    }

    // MARK: Helpers

    private func launch(page: String?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo", "-showIntro"] + (page.map { ["-showcaseLink", $0] } ?? [])
        app.launch()
        return app
    }

    /// The splash has faded out completely.
    private func splashEnds(in app: XCUIApplication, within timeout: TimeInterval) -> Bool {
        let splash = app.descendants(matching: .any)["launch.splash"]
        return splash.waitForNonExistence(timeout: timeout)
    }

    /// Onboarding (first run) or the tabs.
    private func appIsThere(_ app: XCUIApplication) -> Bool {
        app.buttons["Skip"].waitForExistence(timeout: 2) || app.tabBars.buttons["Projects"].exists
    }

    private func snap(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["AVLTCONNECT_UI_SCREENSHOTS"] else { return }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url.appendingPathComponent("\(name).png"))
    }
}
