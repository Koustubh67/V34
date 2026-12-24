import XCTest
@testable import AVlTConnect

/// A quick estimate is a draft until the user enters something: leaving it untouched must not
/// leave an empty "Quick Estimate" project behind, here or in the cloud.
@MainActor
final class QuickEstimateDraftTests: XCTestCase {
    private let engine = PaintCalculatorEngine()

    private func makeStore(repository: SpyRepository? = nil) async -> ProjectStore {
        let auth: AuthServicing? = repository == nil ? nil : FakeAuth()
        let store = ProjectStore(repository: repository, auth: auth, imageStore: LocalImageStore())
        await store.start()
        return store
    }

    func testQuickEstimateStaysOutOfTheListUntilSomethingIsEntered() async throws {
        let store = await makeStore()
        let list = ProjectListViewModel(store: store, engine: engine)

        let created = list.createQuickEstimate()

        XCTAssertTrue(store.isDraft(created.project.id))
        XCTAssertEqual(store.project(id: created.project.id)?.rooms.map(\.id), [created.room.id])
        XCTAssertTrue(list.projects.isEmpty, "An untouched quick estimate shouldn't be listed")
    }

    func testLeavingAnUntouchedQuickEstimateDiscardsIt() async throws {
        let store = await makeStore()
        let list = ProjectListViewModel(store: store, engine: engine)
        let created = list.createQuickEstimate()
        let route = AppRoute.room(projectID: created.project.id, roomID: created.room.id)

        // Opening the room and closing it again (which saves) changes nothing.
        let room = try XCTUnwrap(RoomDetailViewModel(projectID: created.project.id, roomID: created.room.id, store: store, engine: engine))
        list.discardLeftDrafts(path: [route])
        room.saveNow()
        XCTAssertNotNil(store.project(id: created.project.id), "Still on screen, so it's kept for now")

        list.discardLeftDrafts(path: [])

        XCTAssertNil(store.project(id: created.project.id))
        XCTAssertFalse(store.isDraft(created.project.id))
        XCTAssertTrue(store.projects.isEmpty)
    }

    func testEnteringARoomSizeKeepsTheQuickEstimate() async throws {
        let store = await makeStore()
        let list = ProjectListViewModel(store: store, engine: engine)
        let created = list.createQuickEstimate()
        let room = try XCTUnwrap(RoomDetailViewModel(projectID: created.project.id, roomID: created.room.id, store: store, engine: engine))

        room.roomLength = 12
        room.roomWidth = 10

        // Kept at once, with no debounce, so going back straight after typing can't lose it.
        XCTAssertFalse(store.isDraft(created.project.id))
        XCTAssertEqual(store.room(id: created.room.id, projectID: created.project.id)?.walls.count, 4)
        list.discardLeftDrafts(path: [])
        XCTAssertEqual(list.projects.map(\.id), [created.project.id])
    }

    func testDiscardingDraftsLeavesSavedProjectsAlone() async throws {
        let store = await makeStore()
        let list = ProjectListViewModel(store: store, engine: engine)
        let saved = store.createProject(name: "Kitchen", currencySymbol: "$", unitSystem: .feet)
        _ = list.createQuickEstimate()

        list.discardLeftDrafts(path: [])

        XCTAssertEqual(store.projects.map(\.id), [saved.id])
    }

    // MARK: Cloud

    func testUntouchedDraftIsNeverUploaded() async throws {
        let repository = SpyRepository()
        let store = await makeStore(repository: repository)
        let list = ProjectListViewModel(store: store, engine: engine)

        _ = list.createQuickEstimate()
        list.discardLeftDrafts(path: [])

        XCTAssertTrue(repository.savedProjectIDs.isEmpty)
        XCTAssertTrue(repository.savedRoomIDs.isEmpty)
        XCTAssertTrue(repository.deletedProjectIDs.isEmpty, "Nothing was uploaded, so nothing to delete")
    }

    func testDraftIsUploadedWithItsRoomOnTheFirstChange() async throws {
        let repository = SpyRepository()
        let store = await makeStore(repository: repository)
        let created = ProjectListViewModel(store: store, engine: engine).createQuickEstimate()
        let room = try XCTUnwrap(RoomDetailViewModel(projectID: created.project.id, roomID: created.room.id, store: store, engine: engine))

        room.setColor(hex: "#A3B18A", name: "Sage Green")

        XCTAssertEqual(repository.savedProjectIDs, [created.project.id])
        XCTAssertEqual(repository.savedRoomIDs, [created.room.id])
    }

    func testDatabaseUpdatesDoNotDropAnOpenDraft() async throws {
        let repository = SpyRepository()
        let store = await makeStore(repository: repository)
        let created = ProjectListViewModel(store: store, engine: engine).createQuickEstimate()
        let other = Project(name: "From another device", currencySymbol: "$", unitSystem: .feet)

        repository.sendRemote([other])
        try await waitUntil { store.project(id: other.id) != nil }

        XCTAssertEqual(store.projects.map(\.id), [created.project.id, other.id])
        XCTAssertTrue(store.isDraft(created.project.id))
    }

    private func waitUntil(_ condition: @escaping () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition())
    }
}

// MARK: - Fakes (FakeAuth is shared, in ColorAdvisorTests)

private final class SpyRepository: ProjectRepositoryProtocol {
    private final class Listener: RepositoryListener {
        func cancel() {}
    }

    private(set) var savedProjectIDs: [String] = []
    private(set) var savedRoomIDs: [String] = []
    private(set) var deletedProjectIDs: [String] = []
    private var onChange: (([Project]) -> Void)?

    func sendRemote(_ projects: [Project]) { onChange?(projects) }

    func observeProjects(uid: String, onChange: @escaping ([Project]) -> Void, onError: @escaping (Error) -> Void) -> RepositoryListener {
        self.onChange = onChange
        return Listener()
    }

    func saveProjectInfo(_ project: Project, uid: String) throws { savedProjectIDs.append(project.id) }
    func deleteProject(id: String, uid: String) { deletedProjectIDs.append(id) }
    func saveRoom(_ room: Room, projectID: String, uid: String) throws { savedRoomIDs.append(room.id) }
    func deleteRoom(id: String, projectID: String, uid: String) {}
    func saveUserProfile(uid: String, preferredUnit: UnitSystem, currencySymbol: String, isNewUser: Bool) {}
    func fetchPricingPresets() async -> [PricingPreset] { [] }
}
