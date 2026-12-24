import XCTest

/// Captures every main screen with in-memory sample data (`-demo`, Debug builds only), e.g. for
/// design review or App Store screenshots. Skipped unless AVLTCONNECT_UI_SCREENSHOTS is set:
///
///     TEST_RUNNER_AVLTCONNECT_UI_SCREENSHOTS=/tmp/shots xcodebuild test ... \
///       -only-testing:"AVl-T ConnectUITests/AVlTConnectScreenshotTests"
final class AVlTConnectScreenshotTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        guard let path = ProcessInfo.processInfo.environment["AVLTCONNECT_UI_SCREENSHOTS"] else {
            throw XCTSkip("Set AVLTCONNECT_UI_SCREENSHOTS to a folder to capture screenshots.")
        }
        folder = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        continueAfterFailure = true
    }

    func testCaptureScreens() {
        var app = launch("-demo", "empty")
        snap("01-empty", app)

        app = launch("-demo", "empty", "-demoSheet", "new")
        let bedroom = app.buttons["Master Bedroom"]
        if bedroom.waitForExistence(timeout: 5) { bedroom.tap() }
        snap("02-new-project", app)

        app = launch("-demo")
        snap("03-home", app)

        app = launch("-demo", "-demoRoute", "project")
        snap("04-project", app)

        app = launch("-demo", "-demoRoute", "newroom")
        snap("05-room-new", app)
        type("12", into: app.textFields["Room length"])
        type("10", into: app.textFields["Room width"])
        dismissKeyboard(app)
        snap("06-room-new-sized", app)

        app = launch("-demo", "-demoRoute", "room")
        snap("07-room-top", app)
        for index in 1...4 {
            app.swipeUp(velocity: .slow)
            snap("08-room-scroll-\(index)", app)
        }

        app = launch("-demo", "-demoRoute", "room", "-demoSheet", "advanced")
        for _ in 1...6 { app.swipeUp(velocity: .fast) }
        snap("09-room-advanced", app)

        app = launch("-demo", "-demoRoute", "room", "-demoSheet", "breakdown")
        snap("10-breakdown", app)
        app.swipeUp(velocity: .slow)
        snap("11-breakdown-cans", app)

        app = launch("-demo", "-demoRoute", "room", "-demoSheet", "colors")
        snap("12-colors", app)

        app = launch("-demo", "-demoRoute", "room", "-demoSheet", "opening")
        snap("13-opening", app)

        app = launch("-demo", "-demoRoute", "room", "-demoSheet", "visualizer")
        snap("14-visualizer", app)

        app = launch("-demo", "-demoRoute", "project", "-demoSheet", "summary")
        snap("15-shopping-list", app)
        app.swipeUp(velocity: .slow)
        snap("16-shopping-list-bottom", app)
    }

    // MARK: Helpers

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        _ = app.wait(for: .runningForeground, timeout: 5)
        dismissSystemAlerts(timeout: 3)
        sleep(1) // let entry animations settle
        dismissSystemAlerts(timeout: 0.5)
        return app
    }

    private func type(_ text: String, into field: XCUIElement) {
        guard field.waitForExistence(timeout: 5) else { return }
        field.tap()
        field.typeText(text)
    }

    private func dismissKeyboard(_ app: XCUIApplication) {
        let done = app.toolbars.buttons["Done"]
        if done.exists { done.tap() }
        sleep(1)
    }

    /// Simulators signed into an Apple Account keep showing a password prompt over the app.
    private func dismissSystemAlerts(timeout: TimeInterval) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let notNow = springboard.buttons["Not Now"]
        if notNow.waitForExistence(timeout: timeout) {
            notNow.tap()
            sleep(1)
        }
    }

    private func snap(_ name: String, _ app: XCUIApplication) {
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: folder.appendingPathComponent("\(name).png"))
    }
}
