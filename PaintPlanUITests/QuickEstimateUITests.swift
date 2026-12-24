import XCTest

/// Quick estimate from the empty home screen, with in-memory demo data (`-demo empty`, no Firebase).
final class QuickEstimateUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-demo", "empty"]
        app.launch()
    }

    private var quickEstimate: XCUIElement { app.buttons["Quick estimate, no photo needed"] }
    private var quickEstimateCard: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Quick Estimate'")).firstMatch
    }
    private var lengthField: XCUIElement { app.textFields["Room length"] }

    func testGoingBackWithoutEnteringAnythingLeavesNoProject() {
        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 10))
        quickEstimate.tap()
        XCTAssertTrue(lengthField.waitForExistence(timeout: 5), "Quick estimate should open the room")

        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 5), "Back should return to the empty home screen")
        XCTAssertFalse(quickEstimateCard.exists, "No empty project should be left behind")

        // Same with the edge swipe.
        quickEstimate.tap()
        XCTAssertTrue(lengthField.waitForExistence(timeout: 5))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)))
        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 5))
        XCTAssertFalse(quickEstimateCard.exists)
    }

    func testQuickEstimateWithARoomSizeIsKept() {
        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 10))
        quickEstimate.tap()
        enterRoomSize()

        app.navigationBars.buttons.element(boundBy: 0).tap()

        XCTAssertTrue(quickEstimateCard.waitForExistence(timeout: 5), "A quick estimate with a size is saved")
    }

    func testSavingAQuickEstimateShowsItsShoppingList() {
        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 10))
        quickEstimate.tap()
        enterRoomSize()

        let save = app.buttons["Save Room"]
        for _ in 0..<12 where !(save.exists && save.isHittable) { app.swipeUp() }
        save.tap()

        XCTAssertTrue(app.buttons["Shopping List"].waitForExistence(timeout: 5), "Saving should show the project")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(quickEstimateCard.waitForExistence(timeout: 5))
    }

    func testDeletingTheQuickEstimateRoomLeavesNoProject() {
        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 10))
        quickEstimate.tap()
        enterRoomSize()

        let delete = app.buttons["Delete Room"]
        for _ in 0..<12 where !(delete.exists && delete.isHittable) { app.swipeUp() }
        delete.tap()
        let confirm = app.sheets.buttons["Delete Room"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()

        XCTAssertTrue(quickEstimate.waitForExistence(timeout: 5), "Should be back on the empty home screen")
        XCTAssertFalse(quickEstimateCard.exists)
    }

    /// A room opened from its project still goes back to that project on save.
    func testSavingARoomInsideAProjectGoesBackToIt() {
        app.terminate()
        app.launchArguments = ["-demo", "-demoRoute", "room"]
        app.launch()

        let save = app.buttons["Save Room"]
        XCTAssertTrue(app.buttons["Estimate details"].waitForExistence(timeout: 10))
        for _ in 0..<12 where !(save.exists && save.isHittable) { app.swipeUp() }
        save.tap()

        XCTAssertTrue(app.buttons["Shopping List"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Home Repaint"].exists)
    }

    private func enterRoomSize() {
        XCTAssertTrue(lengthField.waitForExistence(timeout: 5))
        lengthField.tap()
        lengthField.typeText("12")
        let width = app.textFields["Room width"]
        width.tap()
        width.typeText("10")
        let done = app.toolbars.buttons["Done"]
        if done.exists { done.tap() }
    }
}
