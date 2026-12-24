import Foundation
import Observation

/// How far a room is through the guided flow, for its card on the project screen.
struct RoomProgress: Equatable {
    var hasColor: Bool
    var hasSize: Bool
    var hasPrice: Bool

    /// The single most useful next action, or nil when the room is complete.
    var nextStep: String? {
        if !hasSize { return "Add room size" }
        if !hasColor { return "Pick a color" }
        if !hasPrice { return "Add a paint price" }
        return nil
    }
}

@MainActor
@Observable
final class ProjectDetailViewModel {
    let projectID: String
    private let store: ProjectStore
    private let engine: PaintCalculatorEngine

    init(projectID: String, store: ProjectStore, engine: PaintCalculatorEngine) {
        self.projectID = projectID
        self.store = store
        self.engine = engine
    }

    var project: Project? { store.project(id: projectID) }

    var summary: ProjectEstimateSummary? {
        project.map(engine.summary(for:))
    }

    var unit: UnitSystem { project?.unitSystem ?? .feet }
    var currency: String { project?.currencySymbol ?? "$" }

    var roomSuggestions: [String] {
        let used = Set(project?.rooms.map { $0.name.lowercased() } ?? [])
        return RoomCatalog.commonNames.filter { !used.contains($0.lowercased()) }
    }

    /// True once any room has measurements, so a shopping list makes sense.
    var hasShoppingList: Bool {
        summary?.lines.contains { $0.result.hasMeasurements } ?? false
    }

    func progress(for line: RoomEstimateLine) -> RoomProgress {
        RoomProgress(
            hasColor: line.room.visualization.flatMap { ColorMath.normalizedHex($0.selectedHex) } != nil,
            hasSize: line.result.hasMeasurements,
            hasPrice: line.room.userPricePerUnit > 0 || !line.room.canPriceOverrides.isEmpty
        )
    }

    /// e.g. "2 × 1 Gallon + 1 × 1 Quart"
    func purchaseText(for line: RoomEstimateLine) -> String? {
        let plan = line.result.paintPlan
        return plan.isEmpty ? nil : DisplayFormat.cans(plan.items)
    }

    func colorName(for room: Room) -> String? {
        guard let viz = room.visualization, let hex = ColorMath.normalizedHex(viz.selectedHex) else { return nil }
        return viz.shadeName.isEmpty ? hex : viz.shadeName
    }

    func roomHexes() -> [String] {
        var seen = Set<String>()
        return (project?.rooms ?? []).compactMap { room in
            guard let hex = room.visualization.flatMap({ ColorMath.normalizedHex($0.selectedHex) }),
                  seen.insert(hex).inserted else { return nil }
            return hex
        }
    }

    func costText(_ value: Double) -> String { DisplayFormat.money(value, symbol: currency) }

    func detailText(for line: RoomEstimateLine) -> String {
        let r = line.result
        guard r.hasMeasurements else { return "Add wall measurements" }
        var parts = [DisplayFormat.area(r.netPaintableArea + r.trimArea, unit: unit)]
        if r.totalPurchasedVolume > 0 {
            parts.append(DisplayFormat.volume(r.totalPurchasedVolume, unit: unit))
        }
        return parts.joined(separator: " · ")
    }

    func addRoom(named name: String) -> Room? {
        store.addRoom(named: name, to: projectID)
    }

    func duplicateRoom(_ room: Room) {
        store.duplicateRoom(id: room.id, in: projectID)
    }

    func deleteRoom(_ room: Room) {
        store.deleteRoom(id: room.id, in: projectID)
    }

    func renameRoom(_ room: Room, to name: String) {
        store.renameRoom(id: room.id, in: projectID, to: name)
    }

    func deleteProject() {
        store.deleteProject(id: projectID)
    }

    func renameProject(to name: String) {
        store.renameProject(id: projectID, to: name)
    }
}
