import XCTest

/// Drives the main user journey against the real app (live Firebase).
/// Set AVLTCONNECT_UI_SCREENSHOTS to a folder to save a screenshot per step.
final class AVlTConnectFlowUITests: XCTestCase {
    private let projectName = "UI Test Bedroom"
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-skipOnboarding"]
        app.launch()
        dismissSystemAlerts()
    }

    func test1_CreateProjectRoomAndEstimate() throws {
        let newProject = app.buttons["New Project"].firstMatch
        XCTAssertTrue(newProject.waitForExistence(timeout: 15))
        snap("01-home")
        newProject.tap()

        // One sheet: pick the room, name the project, create.
        let bedroom = app.buttons["Master Bedroom"]
        XCTAssertTrue(bedroom.waitForExistence(timeout: 5), "New Project sheet should offer rooms")
        bedroom.tap()
        type(projectName, into: app.textFields["Project name"])
        snap("02-new-project")
        app.buttons["Create Project"].tap()

        // A single picked room opens straight into the calculator.
        type("12", into: app.textFields["Room length"])
        type("10", into: app.textFields["Room width"])
        let keyboardDone = app.toolbars.buttons["Done"]
        if keyboardDone.exists { keyboardDone.tap() }
        snap("03-room-size")

        // Doors & windows counters
        let addDoor = app.buttons["Add door"]
        scrollUntilVisible(addDoor)
        addDoor.tap()
        app.buttons["Add window"].tap()
        snap("04-openings")

        // Market price preset
        let preset = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Standard Matte'")).firstMatch
        scrollUntilVisible(preset)
        preset.tap()
        snap("05-price")

        let details = app.buttons["Estimate details"]
        XCTAssertTrue(details.waitForExistence(timeout: 5))
        XCTAssertTrue(details.isEnabled)
        details.tap()
        XCTAssertTrue(app.staticTexts["Paintable area"].waitForExistence(timeout: 5))
        snap("06-breakdown")
        app.swipeUp()
        snap("07-breakdown-cans")
        app.buttons["Done"].tap()

        // Visualizer opens (photo picking is out-of-process, so only the empty state is checked)
        let visualize = app.buttons["Try on My Wall"]
        scrollUntilVisible(visualize, swipeUp: false)
        visualize.tap()
        XCTAssertTrue(app.staticTexts["See the color on your own wall"].waitForExistence(timeout: 5))
        snap("08-visualizer")
        app.buttons["Cancel"].tap()

        // Back to project → shopping list + PDF
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let shopping = app.buttons["Shopping List"]
        XCTAssertTrue(shopping.waitForExistence(timeout: 5))
        snap("09-project")
        shopping.tap()
        let share = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Share Store Checklist'")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10), "PDF should be generated")
        snap("10-shopping-list")
        app.buttons["Done"].tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(projectCards.firstMatch.waitForExistence(timeout: 5))
        snap("11-home-with-project")
    }

    func test2_DeleteProject() throws {
        let rows = projectCards
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15), "Project should persist across launches")
        let before = rows.count
        rows.firstMatch.swipeLeft()
        app.buttons["Delete"].tap()
        app.buttons["Delete Project"].tap()
        let removed = expectation(for: NSPredicate(format: "count == %d", before - 1), evaluatedWith: rows)
        wait(for: [removed], timeout: 5)
        snap("12-after-delete")
    }

    /// Project cards are buttons whose label starts with the project name.
    private var projectCards: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", projectName))
    }

    // MARK: Helpers

    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    private func scrollUntilVisible(_ element: XCUIElement, swipeUp: Bool = true, maxSwipes: Int = 10) {
        var swipes = 0
        let limit = app.frame.height - 180
        while swipes < maxSwipes && !(element.exists && element.isHittable && element.frame.maxY < limit && element.frame.minY > 120) {
            if swipeUp { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) }
            swipes += 1
        }
    }

    private func dismissSystemAlerts() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["Not Now", "Cancel"] {
            let button = springboard.buttons[label]
            if button.waitForExistence(timeout: 2) { button.tap() }
        }
    }

    private func snap(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["AVLTCONNECT_UI_SCREENSHOTS"] else { return }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url.appendingPathComponent("\(name).png"))
    }
}
