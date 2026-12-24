import XCTest

/// App Store captures on demo data, in dark mode. Runs only when SCREENSHOT_DIR is set; run it on an
/// iPhone 16 Pro or iPhone 17 simulator, which capture at 1206×2622 natively:
///
///     TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test -project "AVl-T Connect.xcodeproj" \
///       -scheme "AVl-T Connect" -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
///       -only-testing:"AVl-T ConnectUITests/StoreShotsUITests"
///
/// Captures are named without a number (`home.png`); the framer numbers them in upload order
/// (`docs/app-store/captions.json`). Each shot is its own test, so one failing screen doesn't stop the rest.
final class StoreShotsUITests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("SCREENSHOT_DIR not set")
        }
        dir = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    func testHome() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Home Repaint"].waitForExistence(timeout: 8))
        capture(app, "home")
    }

    func testRoom() {
        let app = launch("-demoRoute", "room")
        XCTAssertTrue(app.navigationBars["Living Room"].waitForExistence(timeout: 8))
        capture(app, "room")
    }

    func testBreakdown() {
        let app = launch("-demoRoute", "room", "-demoSheet", "breakdown")
        XCTAssertTrue(app.navigationBars["Living Room Estimate"].waitForExistence(timeout: 8))
        capture(app, "breakdown")
    }

    func testColors() {
        // The bedroom scene, so this shot doesn't repeat the living room from Home and Room.
        let app = launch("-tab", "1", "-colorRoom", "bedroom")
        XCTAssertTrue(app.navigationBars["Colors"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Living Room"].exists || app.staticTexts["Living Room"].exists, "room chip renamed from Hall")
        capture(app, "colors")
    }

    func testColorIdeas() {
        let app = launch("-tab", "1", "-demoSheet", "advisor", "-advisorAsk")
        XCTAssertTrue(app.navigationBars["Color Ideas"].waitForExistence(timeout: 8))
        sleep(2) // the built-in ideas fade in
        capture(app, "ideas")
    }

    func testShoppingList() {
        let app = launch("-demoRoute", "project", "-demoSheet", "summary")
        XCTAssertTrue(app.navigationBars["Shopping List"].waitForExistence(timeout: 8))
        capture(app, "shopping-list")
    }

    // MARK: Helpers

    /// Demo data in memory, no Firebase, and the same look on every simulator: dark appearance,
    /// US dollars and feet, whatever was saved there before.
    private func launch(_ extra: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-demoData", "-skipOnboarding",
                               "-appearanceMode", "2", "-preferredCurrencySymbol", "$", "-preferredUnit", "ft"] + extra
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 8))
        dismissSystemAlerts()
        sleep(2) // entry animations and sheet presentation settle
        return app
    }

    /// Simulators signed into an Apple Account can show a password prompt over the app.
    private func dismissSystemAlerts() {
        let notNow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Not Now"]
        if notNow.waitForExistence(timeout: 1) { notNow.tap(); sleep(1) }
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let data = app.screenshot().pngRepresentation
        XCTAssertNoThrow(try data.write(to: dir.appendingPathComponent("\(name).png")))
    }
}
