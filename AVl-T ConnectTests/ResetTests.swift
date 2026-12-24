import XCTest
@testable import AVlTConnect

@MainActor
final class ResetTests: XCTestCase {
    func testDeleteAllProjectsEmptiesTheStore() async {
        let store = AppDependencies.inMemory().store
        await store.start()
        let first = store.createProject(name: "A", currencySymbol: "$", unitSystem: .feet)
        _ = store.createProject(name: "B", currencySymbol: "$", unitSystem: .feet)
        store.addRoom(named: "Kitchen", to: first.id)
        XCTAssertEqual(store.projects.count, 2)

        store.deleteAllProjects()

        XCTAssertTrue(store.projects.isEmpty)
    }

    func testResetEverythingClearsProfileAndProjects() async {
        let store = AppDependencies.inMemory().store
        await store.start()
        _ = store.createProject(name: "A", currencySymbol: "$", unitSystem: .feet)
        let viewModel = SettingsViewModel(store: store)
        UserDefaults.standard.set(1, forKey: AppPreferences.appearanceKey)
        viewModel.setName("Asha")
        XCTAssertEqual(viewModel.displayName, "Asha")

        viewModel.resetEverything()

        XCTAssertTrue(store.projects.isEmpty)
        XCTAssertTrue(viewModel.isGuest)
        XCTAssertEqual(viewModel.displayName, "Guest")
        XCTAssertEqual(AppPreferences.userName, "")
        // Light/Dark is a display choice, so it survives a reset.
        XCTAssertEqual(UserDefaults.standard.integer(forKey: AppPreferences.appearanceKey), 1)
        UserDefaults.standard.removeObject(forKey: AppPreferences.appearanceKey)
    }
}
