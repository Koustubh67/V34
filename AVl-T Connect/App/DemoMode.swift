#if DEBUG
import Foundation

/// Debug-only sample data for design review and screenshots. Never compiled into release builds.
///
/// Launch arguments:
/// - `-demo` or `-demoData` (sample projects), `-demo empty` (no projects). Uses in-memory storage, no Firebase.
/// - `-resetData`: a fresh install, kept in memory: no projects, and the splash and introduction show again.
/// - `-demoRoute project | room | newroom` opens that screen.
/// - `-demoSheet new | summary | breakdown | colors | visualizer | advanced | opening | advisor` opens a sheet.
@MainActor
enum DemoMode {
    private static let arguments = ProcessInfo.processInfo.arguments

    static var isActive: Bool { arguments.contains("-demo") || arguments.contains("-demoData") || isFreshStart }
    static var isFreshStart: Bool { arguments.contains("-resetData") }
    static var startsEmpty: Bool { value(after: "-demo") == "empty" || isFreshStart }
    static func opens(_ sheet: String) -> Bool { isActive && value(after: "-demoSheet") == sheet }

    private static var projectID: String?
    private static var roomID: String?
    private static var emptyRoomID: String?

    static var initialPath: [AppRoute] {
        guard isActive, let projectID else { return [] }
        switch value(after: "-demoRoute") {
        case "project":
            return [.project(projectID)]
        case "room":
            return roomID.map { [.project(projectID), .room(projectID: projectID, roomID: $0)] } ?? []
        case "newroom":
            return emptyRoomID.map { [.project(projectID), .room(projectID: projectID, roomID: $0)] } ?? []
        default:
            return []
        }
    }

    static func seed(_ store: ProjectStore) {
        let engine = PaintCalculatorEngine()

        let studio = store.createProject(name: "Studio Refresh", currencySymbol: "$", unitSystem: .feet)
        addRoom("Living Room", to: studio.id, store: store, engine: engine,
                color: ("#F4F1EA", "Chalk White", .matte), size: (14, 12, 9), doors: 1, windows: 2, price: 36)

        let home = store.createProject(name: "Home Repaint", currencySymbol: "$", unitSystem: .feet)
        projectID = home.id
        roomID = addRoom("Living Room", to: home.id, store: store, engine: engine,
                         color: ("#A3B18A", "Sage Green", .eggshell), size: (16, 14, 9), doors: 1, windows: 2, price: 36)
        addRoom("Master Bedroom", to: home.id, store: store, engine: engine,
                color: ("#C9DCE8", "Powder Blue", .matte), size: (14, 12, 9), doors: 1, windows: 1, price: 36)
        addRoom("Kitchen", to: home.id, store: store, engine: engine,
                color: ("#C2693E", "Terracotta", .satin), size: (12, 10, 9), doors: 1, windows: 1, price: 47,
                condition: .darkToLight)
        emptyRoomID = store.addRoom(named: "Kids Room", to: home.id)?.id
    }

    @discardableResult
    private static func addRoom(
        _ name: String,
        to projectID: String,
        store: ProjectStore,
        engine: PaintCalculatorEngine,
        color: (hex: String, name: String, finish: FinishType),
        size: (length: Double, width: Double, height: Double),
        doors: Int,
        windows: Int,
        price: Double,
        condition: SurfaceCondition = .colorChange
    ) -> String? {
        guard var room = store.addRoom(named: name, to: projectID) else { return nil }
        room.visualization = WallVisualization(selectedHex: color.hex, shadeName: color.name, finishType: color.finish)
        room.coverageRate = PaintCalculatorEngine.defaultCoverage(for: color.finish, unit: .feet)
        room.walls = engine.fourWallRoom(length: size.length, width: size.width, height: size.height)
        room.ceilingLength = size.length
        room.ceilingWidth = size.width
        room.trimLength = 2 * (size.length + size.width)
        let door = PaintCalculatorEngine.standardDoor(unit: .feet)
        let window = PaintCalculatorEngine.standardWindow(unit: .feet)
        room.openings = [
            Opening(type: .door, label: "Standard Door", width: door.width, height: door.height, count: doors),
            Opening(type: .window, label: "Standard Window", width: window.width, height: window.height, count: windows),
        ].filter { $0.count > 0 }
        room.userPricePerUnit = price
        room.surfaceCondition = condition
        let advice = engine.coatAdvice(condition: condition)
        room.coats = advice.recommendedCoats
        room.includePrimer = advice.primerRequired
        room.primerPricePerUnit = advice.primerRequired ? 28 : 0
        store.saveRoom(room, projectID: projectID)
        return room.id
    }

    private static func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let next = arguments[index + 1]
        return next.hasPrefix("-") ? nil : next
    }
}
#endif
