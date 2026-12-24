import Foundation
import Observation

@MainActor
@Observable
final class ProjectListViewModel {
    private let store: ProjectStore
    private let engine: PaintCalculatorEngine

    // New-project form
    var newProjectName = ""
    var newProjectCurrency = AppPreferences.currencySymbol
    var newProjectUnit = AppPreferences.unitSystem
    /// Rooms picked in the new-project sheet, in the order they were tapped.
    private(set) var selectedRooms: [String] = []

    let roomChoices = RoomCatalog.commonNames
    let currencyOptions = CurrencyCatalog.supportedSymbols

    init(store: ProjectStore, engine: PaintCalculatorEngine) {
        self.store = store
        self.engine = engine
    }

    /// Saved projects. A quick estimate the user hasn't entered anything in yet isn't listed.
    var projects: [Project] { store.projects.filter { !store.isDraft($0.id) } }

    var isLoading: Bool {
        store.syncState == .ready && !store.hasLoadedProjects && projects.isEmpty
    }

    var statusBanner: String? {
        if let error = store.syncError { return error }
        if store.syncState == .waitingForNetwork {
            return "You're offline. New projects are kept on this device and sync once you're connected."
        }
        return nil
    }

    func subtitle(for project: Project) -> String {
        let rooms = project.rooms.count
        let roomText = rooms == 0 ? "No rooms yet" : "\(rooms) room\(rooms == 1 ? "" : "s")"
        return "\(roomText) · \(DisplayFormat.date(project.updatedAt))"
    }

    /// e.g. "₹12,400" or "7.5 L" when no prices are set.
    func totalText(for project: Project) -> String? {
        guard !project.rooms.isEmpty else { return nil }
        let summary = engine.summary(for: project)
        if summary.grandTotal > 0 {
            return DisplayFormat.money(summary.grandTotal, symbol: project.currencySymbol)
        }
        let volume = summary.lines.reduce(0) { $0 + $1.result.totalPurchasedVolume }
        return volume > 0 ? DisplayFormat.volume(volume, unit: project.unitSystem) : nil
    }

    /// The room whose color leads the card, so its picture matches (a kitchen shows a kitchen).
    func leadRoomName(for project: Project) -> String? {
        project.rooms.first(where: { $0.visualization.flatMap { ColorMath.normalizedHex($0.selectedHex) } != nil })?.name
            ?? project.rooms.first?.name
    }

    /// File name of the user's painted photo for the room that leads the card, if there is one.
    func leadPhotoName(for project: Project) -> String? {
        project.rooms.lazy.compactMap { $0.visualization?.localAfterImagePath }.first { !$0.isEmpty }
    }

    func swatchHexes(for project: Project) -> [String] {
        var seen = Set<String>()
        return project.rooms.compactMap { room in
            guard let hex = room.visualization.flatMap({ ColorMath.normalizedHex($0.selectedHex) }),
                  seen.insert(hex).inserted else { return nil }
            return hex
        }
        .prefix(6)
        .map { $0 }
    }

    func resetNewProjectForm() {
        newProjectName = ""
        newProjectCurrency = AppPreferences.currencySymbol
        newProjectUnit = AppPreferences.unitSystem
        selectedRooms = []
    }

    func isRoomSelected(_ name: String) -> Bool { selectedRooms.contains(name) }

    func toggleRoom(_ name: String) {
        if let index = selectedRooms.firstIndex(of: name) {
            selectedRooms.remove(at: index)
        } else {
            selectedRooms.append(name)
        }
    }

    /// Used when the name field is left empty.
    var suggestedProjectName: String {
        switch selectedRooms.count {
        case 0: return "My Paint Project"
        case 1: return "\(selectedRooms[0]) Makeover"
        default: return "Home Repaint"
        }
    }

    var newProjectUnitHint: String {
        newProjectUnit == .feet
            ? "Areas in sq ft, paint in US gallons and quarts."
            : "Areas in m², paint in liters (1, 4, 10 and 20 L cans)."
    }

    /// Creates the project and the picked rooms. Returns the room to open directly
    /// when exactly one was picked, so the user lands right in the calculator.
    func createProject() -> (project: Project, roomToOpen: Room?) {
        let trimmed = newProjectName.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = store.createProject(
            name: trimmed.isEmpty ? suggestedProjectName : trimmed,
            currencySymbol: newProjectCurrency,
            unitSystem: newProjectUnit
        )
        let rooms = selectedRooms.compactMap { store.addRoom(named: $0, to: project.id) }
        return (project, rooms.count == 1 ? rooms.first : nil)
    }

    /// Skips the new-project form: one project with one room, ready for a no-photo estimate.
    /// It's a draft, so leaving it before entering anything doesn't leave an empty project behind.
    func createQuickEstimate() -> (project: Project, room: Room) {
        store.createDraftProject(
            name: "Quick Estimate",
            roomName: "Room",
            currencySymbol: AppPreferences.currencySymbol,
            unitSystem: AppPreferences.unitSystem
        )
    }

    /// Call whenever navigation changes: drafts no longer on screen were left untouched, so they go.
    func discardLeftDrafts(path: [AppRoute]) {
        store.discardDrafts(except: Set(path.map(\.projectID)))
    }

    func delete(_ project: Project) {
        store.deleteProject(id: project.id)
    }

    func rename(_ project: Project, to name: String) {
        store.renameProject(id: project.id, to: name)
    }
}
