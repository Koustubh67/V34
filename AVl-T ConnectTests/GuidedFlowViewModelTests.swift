import XCTest
@testable import AVlTConnect

/// Covers the simplified, guided flow: room size → walls, door/window counters,
/// and creating a project straight into its first room.
@MainActor
final class GuidedFlowViewModelTests: XCTestCase {
    private var store: ProjectStore!
    private let engine = PaintCalculatorEngine()

    override func setUp() async throws {
        store = ProjectStore(repository: nil, auth: nil, imageStore: LocalImageStore())
    }

    private func makeRoomViewModel(unit: UnitSystem = .feet) throws -> RoomDetailViewModel {
        let project = store.createProject(name: "Test", currencySymbol: "$", unitSystem: unit)
        let room = try XCTUnwrap(store.addRoom(named: "Bedroom", to: project.id))
        return try XCTUnwrap(RoomDetailViewModel(projectID: project.id, roomID: room.id, store: store, engine: engine))
    }

    // MARK: Room size

    func testNewRoomStartsInRoomSizeModeWithDefaultHeight() throws {
        let vm = try makeRoomViewModel()
        XCTAssertEqual(vm.measureMode, .roomSize)
        XCTAssertEqual(vm.roomHeight, PaintCalculatorEngine.defaultWallHeight(unit: .feet))
        XCTAssertTrue(vm.room.walls.isEmpty)
        XCTAssertFalse(vm.hasEstimate)
        XCTAssertEqual(vm.roomSizePrompt, "Enter the room's length and width.")
    }

    func testRoomSizeBuildsFourWallsOnlyWhenComplete() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 12
        XCTAssertTrue(vm.room.walls.isEmpty, "No half-measured estimate until every size is entered")
        XCTAssertEqual(vm.roomSizePrompt, "Enter the room's width.")

        vm.roomWidth = 10
        XCTAssertEqual(vm.room.walls.map(\.width), [12, 10, 12, 10])
        XCTAssertTrue(vm.room.walls.allSatisfy { $0.height == 9 })
        XCTAssertEqual(vm.room.ceilingLength, 12)
        XCTAssertEqual(vm.room.ceilingWidth, 10)
        XCTAssertEqual(vm.room.trimLength, 44)
        XCTAssertNil(vm.roomSizePrompt)
        XCTAssertTrue(vm.hasEstimate)
        XCTAssertEqual(vm.result.grossWallArea, 2 * (12 + 10) * 9, accuracy: 0.001)
    }

    func testEditingRoomSizeKeepsWallsAndTheirOpenings() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 12
        vm.roomWidth = 10
        let ids = vm.room.walls.map(\.id)
        XCTAssertNil(vm.addOpening(type: .window, label: "Bay", width: 5, height: 4, count: 1, wallID: ids[0]))

        vm.roomLength = 14
        XCTAssertEqual(vm.room.walls.map(\.id), ids)
        XCTAssertEqual(vm.room.walls.map(\.width), [14, 10, 14, 10])
        XCTAssertEqual(vm.room.openings.first?.wallID, ids[0])
    }

    func testClearingASizeClearsWallsAndDetachesOpenings() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 12
        vm.roomWidth = 10
        let wallID = vm.room.walls[0].id
        vm.addOpening(type: .window, label: "", width: 4, height: 3, count: 1, wallID: wallID)

        vm.roomWidth = 0
        XCTAssertTrue(vm.room.walls.isEmpty)
        XCTAssertNil(vm.room.openings.first?.wallID)
        XCTAssertFalse(vm.hasEstimate)
    }

    func testReopeningARoomDoesNotRewriteIt() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 12
        vm.roomWidth = 10
        // A user tweak that the room-size fields would otherwise overwrite.
        vm.room.trimLength = 30
        vm.saveNow()

        let reopened = try XCTUnwrap(
            RoomDetailViewModel(projectID: vm.projectID, roomID: vm.room.id, store: store, engine: engine)
        )
        XCTAssertEqual(reopened.measureMode, .roomSize)
        XCTAssertEqual(reopened.roomLength, 12)
        XCTAssertEqual(reopened.roomWidth, 10)
        XCTAssertEqual(reopened.roomHeight, 9)
        XCTAssertEqual(reopened.room, vm.room)
        XCTAssertEqual(reopened.room.trimLength, 30)
    }

    func testIrregularRoomOpensWallByWall() throws {
        let vm = try makeRoomViewModel()
        vm.measureMode = .walls
        vm.addWall()
        vm.addWall()
        vm.addWall()
        for index in vm.room.walls.indices { vm.room.walls[index].width = Double(10 + index) }
        vm.saveNow()

        let reopened = try XCTUnwrap(
            RoomDetailViewModel(projectID: vm.projectID, roomID: vm.room.id, store: store, engine: engine)
        )
        XCTAssertEqual(reopened.measureMode, .walls)
        XCTAssertEqual(reopened.room.walls.count, 3)
    }

    func testSwitchingBackToRoomSizeFillsFieldsWithoutRewritingWalls() throws {
        let vm = try makeRoomViewModel()
        vm.measureMode = .walls
        vm.addWall()
        vm.addWall()
        vm.addWall()
        let walls = vm.room.walls

        vm.measureMode = .roomSize
        XCTAssertEqual(vm.room.walls, walls)
        XCTAssertTrue(vm.roomSizeWillReplaceWalls)
    }

    // MARK: Doors & windows

    func testDoorAndWindowCounters() throws {
        let vm = try makeRoomViewModel()
        // Counters work even before the room is measured.
        XCTAssertNil(vm.addStandardOpening(.door))
        XCTAssertNil(vm.addStandardOpening(.window))
        XCTAssertNil(vm.addStandardOpening(.window))
        XCTAssertEqual(vm.standardCount(.door), 1)
        XCTAssertEqual(vm.standardCount(.window), 2)
        XCTAssertEqual(vm.room.openings.count, 2, "Same-size openings are grouped")

        vm.removeStandardOpening(.window)
        XCTAssertEqual(vm.standardCount(.window), 1)
        vm.removeStandardOpening(.door)
        XCTAssertEqual(vm.standardCount(.door), 0)
        XCTAssertTrue(vm.customOpenings.isEmpty)
    }

    func testOpeningsThatDoNotFitAreRejected() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 4
        vm.roomWidth = 4
        vm.roomHeight = 3

        let message = vm.addOpening(type: .custom, label: "Glass wall", width: 20, height: 3, count: 1, wallID: nil)
        XCTAssertNotNil(message)
        XCTAssertTrue(vm.room.openings.isEmpty)
    }

    func testCustomOpeningCount() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 16
        vm.roomWidth = 14
        vm.addOpening(type: .door, label: "Closet", width: 5, height: 7, count: 1, wallID: nil)
        let id = try XCTUnwrap(vm.customOpenings.first?.id)

        XCTAssertNil(vm.setOpeningCount(id: id, to: 3))
        XCTAssertEqual(vm.customOpenings.first?.count, 3)
        XCTAssertNil(vm.setOpeningCount(id: id, to: 0))
        XCTAssertTrue(vm.customOpenings.isEmpty)
    }

    // MARK: Pricing

    func testPickingAPricePresetGivesACost() throws {
        let vm = try makeRoomViewModel()
        vm.roomLength = 12
        vm.roomWidth = 10
        XCTAssertFalse(vm.hasPrice)

        let preset = try XCTUnwrap(vm.paintPresets.first)
        vm.applyPreset(preset)
        XCTAssertTrue(vm.isPresetSelected(preset))
        XCTAssertTrue(vm.hasPrice)
        XCTAssertGreaterThan(vm.result.totalCost, 0)
    }

    // MARK: New project

    func testCreatingAProjectWithOneRoomOpensThatRoom() {
        let vm = ProjectListViewModel(store: store, engine: engine)
        vm.toggleRoom("Kitchen")
        XCTAssertEqual(vm.suggestedProjectName, "Kitchen Makeover")

        let created = vm.createProject()
        XCTAssertEqual(created.project.name, "Kitchen Makeover")
        XCTAssertEqual(created.roomToOpen?.name, "Kitchen")
        XCTAssertEqual(store.project(id: created.project.id)?.rooms.map(\.name), ["Kitchen"])
    }

    func testCreatingAProjectWithSeveralRoomsStaysOnTheProject() {
        let vm = ProjectListViewModel(store: store, engine: engine)
        vm.toggleRoom("Kitchen")
        vm.toggleRoom("Bathroom")
        vm.toggleRoom("Office")
        vm.toggleRoom("Bathroom")
        vm.newProjectName = "  Spring Refresh  "

        let created = vm.createProject()
        XCTAssertEqual(created.project.name, "Spring Refresh")
        XCTAssertNil(created.roomToOpen)
        XCTAssertEqual(store.project(id: created.project.id)?.rooms.map(\.name), ["Kitchen", "Office"])
    }

    func testCreatingAnEmptyProjectUsesTheDefaultName() {
        let vm = ProjectListViewModel(store: store, engine: engine)
        let created = vm.createProject()
        XCTAssertEqual(created.project.name, "My Paint Project")
        XCTAssertNil(created.roomToOpen)
        XCTAssertEqual(vm.subtitle(for: created.project).hasPrefix("No rooms yet"), true)
    }
}
