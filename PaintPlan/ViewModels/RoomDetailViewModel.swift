import Foundation
import Observation
import RoomPlan

/// Result of the visualizer's "Use This Color in Calculator" action.
struct VisualizationTransfer: Sendable {
    var visualization: WallVisualization
    var suggestedCondition: SurfaceCondition?
}

/// Drives the room calculator: edits a local copy of the room, recalculates on every
/// change and autosaves (debounced) through the store.
@MainActor
@Observable
final class RoomDetailViewModel {
    enum CoatOption: Hashable, CaseIterable {
        case one, two, three, custom

        var label: String {
            switch self {
            case .one: return "1"
            case .two: return "2"
            case .three: return "3"
            case .custom: return "4+"
            }
        }
    }

    /// How walls are entered: one room size (most people) or wall by wall.
    enum MeasureMode: String, CaseIterable, Identifiable {
        case roomSize = "Room size"
        case walls = "Wall by wall"
        var id: String { rawValue }
    }

    let projectID: String
    let unit: UnitSystem
    let currency: String
    private let store: ProjectStore
    private let engine: PaintCalculatorEngine

    var room: Room {
        didSet { roomDidChange(from: oldValue) }
    }

    private(set) var result: PaintEstimateResult = .empty
    private var customCoatsSelected = false

    var measureMode: MeasureMode {
        didSet { if measureMode == .roomSize && oldValue != .roomSize { syncRoomSizeFromWalls() } }
    }

    // Room-size inputs. Editing any of them rebuilds the four walls.
    var roomLength: Double { didSet { applyRoomSize() } }
    var roomWidth: Double { didSet { applyRoomSize() } }
    var roomHeight: Double { didSet { applyRoomSize() } }

    @ObservationIgnored private var isSyncingRoomSize = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var isDeleted = false

    init?(projectID: String, roomID: String, store: ProjectStore, engine: PaintCalculatorEngine) {
        guard let project = store.project(id: projectID),
              let room = project.rooms.first(where: { $0.id == roomID }) else { return nil }
        self.projectID = projectID
        self.unit = project.unitSystem
        self.currency = project.currencySymbol
        self.store = store
        self.engine = engine
        self.room = room
        // Each observed property is initialized exactly once so no didSet rewrites the room on open.
        let rect = Self.rectangle(room.walls)
        self.measureMode = (rect != nil || room.walls.isEmpty) ? .roomSize : .walls
        self.roomLength = rect?.length ?? 0
        self.roomWidth = rect?.width ?? 0
        self.roomHeight = rect?.height
            ?? room.walls.first?.height
            ?? PaintCalculatorEngine.defaultWallHeight(unit: project.unitSystem)
        self.customCoatsSelected = room.coats > 3
        self.result = engine.estimate(for: room, unit: project.unitSystem)
    }

    // MARK: Change handling & autosave

    private func roomDidChange(from old: Room) {
        guard old != room else { return }

        // Sensible auto-fills when sections are switched on.
        if room.includeTrim && !old.includeTrim {
            // Baseboards run along every wall, so the perimeter is a good starting length.
            if room.trimLength <= 0 { room.trimLength = room.walls.reduce(0) { $0 + max(0, $1.width) } }
            if room.trimHeight <= 0 { room.trimHeight = PaintCalculatorEngine.defaultTrimHeight(unit: unit) }
        }
        if room.includeCeiling && !old.includeCeiling && room.ceilingLength <= 0 && room.ceilingWidth <= 0 {
            if let floor = floorDimensionsFromWalls() {
                room.ceilingLength = floor.length
                room.ceilingWidth = floor.width
            }
        }

        result = engine.estimate(for: room, unit: unit)
        scheduleSave()
    }

    private func scheduleSave() {
        // The first change to a quick-estimate draft is what keeps it, so save that one right
        // away: leaving straight after typing must not throw the draft away.
        if store.isDraft(projectID) {
            saveNow()
            return
        }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard !isDeleted else { return }
        store.saveRoom(room, projectID: projectID)
    }

    /// Removes this room. Later autosaves are ignored so it can't come back.
    func deleteRoom() {
        isDeleted = true
        saveTask?.cancel()
        saveTask = nil
        store.deleteRoom(id: room.id, in: projectID)
    }

    // MARK: Color & finish

    var hasColor: Bool {
        room.visualization.flatMap { ColorMath.rgb(fromHex: $0.selectedHex) } != nil
    }

    var colorTitle: String {
        guard let viz = room.visualization, hasColor else { return "No color chosen yet" }
        return viz.shadeName.isEmpty ? viz.selectedHex.uppercased() : viz.shadeName
    }

    var finish: FinishType {
        get { room.visualization?.finishType ?? .matte }
        set {
            guard newValue != finish else { return }
            var updated = room
            let previousDefault = PaintCalculatorEngine.defaultCoverage(for: finish, unit: unit)
            var viz = updated.visualization ?? WallVisualization(selectedHex: "", shadeName: "", finishType: newValue)
            viz.finishType = newValue
            updated.visualization = viz
            if updated.coverageRate <= 0 || abs(updated.coverageRate - previousDefault) < 0.001 {
                updated.coverageRate = PaintCalculatorEngine.defaultCoverage(for: newValue, unit: unit)
            }
            room = updated
        }
    }

    var featuredColors: [PaletteColor] { ColorPaletteCatalog.featured }

    func isSelectedColor(_ hex: String) -> Bool {
        guard hasColor, let current = room.visualization?.selectedHex else { return false }
        return current.caseInsensitiveCompare(hex) == .orderedSame
    }

    var selectedHex: String? { hasColor ? room.visualization?.selectedHex : nil }

    func setColor(hex: String, name: String) {
        guard let normalized = ColorMath.normalizedHex(hex) else { return }
        var viz = room.visualization ?? WallVisualization(selectedHex: normalized, shadeName: name, finishType: .matte)
        viz.selectedHex = normalized
        viz.shadeName = name
        room.visualization = viz
    }

    func applyVisualization(_ transfer: VisualizationTransfer) {
        var updated = room
        let previousDefault = PaintCalculatorEngine.defaultCoverage(for: finish, unit: unit)
        let oldImages = [updated.visualization?.localBeforeImagePath, updated.visualization?.localAfterImagePath]

        updated.visualization = transfer.visualization
        if updated.coverageRate <= 0 || abs(updated.coverageRate - previousDefault) < 0.001 {
            updated.coverageRate = PaintCalculatorEngine.defaultCoverage(for: transfer.visualization.finishType, unit: unit)
        }
        // Photos can't reveal fresh plaster, so keep that if the user chose it.
        if let condition = transfer.suggestedCondition, updated.surfaceCondition != .freshPlaster {
            updated.surfaceCondition = condition
        }
        let advice = engine.coatAdvice(
            condition: updated.surfaceCondition,
            originalHex: transfer.visualization.originalWallHex,
            targetHex: transfer.visualization.selectedHex
        )
        updated.coats = advice.recommendedCoats
        updated.includePrimer = advice.primerRequired
        customCoatsSelected = false
        room = updated

        let keep = Set([transfer.visualization.localBeforeImagePath, transfer.visualization.localAfterImagePath].compactMap { $0 })
        store.imageStore.delete(oldImages.filter { $0.map { !keep.contains($0) } ?? false })
        saveNow()
    }

    var afterImageName: String? { room.visualization?.localAfterImagePath }

    // MARK: Coat advisor

    var advice: CoatAdvice {
        engine.coatAdvice(
            condition: room.surfaceCondition,
            originalHex: room.visualization?.originalWallHex,
            targetHex: room.visualization?.selectedHex
        )
    }

    var isFollowingAdvice: Bool {
        room.coats == advice.recommendedCoats && room.includePrimer == advice.primerRequired
    }

    func applyAdvice() {
        let advice = self.advice
        var updated = room
        updated.coats = advice.recommendedCoats
        updated.includePrimer = advice.primerRequired
        customCoatsSelected = false
        room = updated
    }

    var coatOption: CoatOption {
        get {
            if customCoatsSelected || room.coats > 3 { return .custom }
            switch room.coats {
            case 1: return .one
            case 3: return .three
            default: return .two
            }
        }
        set {
            switch newValue {
            case .one: customCoatsSelected = false; room.coats = 1
            case .two: customCoatsSelected = false; room.coats = 2
            case .three: customCoatsSelected = false; room.coats = 3
            case .custom:
                customCoatsSelected = true
                if room.coats < 4 { room.coats = 4 }
            }
        }
    }

    // MARK: Walls

    func addWall() {
        let height = room.walls.last?.height ?? (roomHeight > 0 ? roomHeight : PaintCalculatorEngine.defaultWallHeight(unit: unit))
        room.walls.append(Wall(name: "Wall \(room.walls.count + 1)", width: 0, height: height))
    }

    func deleteWalls(at offsets: IndexSet) {
        var updated = room
        let removedIDs = Set(offsets.map { updated.walls[$0].id })
        updated.walls.remove(atOffsets: offsets)
        updated.openings = updated.openings.map { opening in
            var o = opening
            if let wallID = o.wallID, removedIDs.contains(wallID) { o.wallID = nil }
            return o
        }
        room = updated
    }

    func deleteWall(id: String) {
        guard let index = room.walls.firstIndex(where: { $0.id == id }) else { return }
        deleteWalls(at: IndexSet(integer: index))
    }

    /// Rebuilds a four-wall rectangular room from length × width × height.
    /// Walls are cleared until all three are entered, so no half-measured estimate shows.
    private func applyRoomSize() {
        guard measureMode == .roomSize, !isSyncingRoomSize else { return }
        let length = max(0, roomLength), width = max(0, roomWidth), height = max(0, roomHeight)
        var updated = room
        if length > 0, width > 0, height > 0 {
            let widths = [length, width, length, width]
            if updated.walls.count == 4 {
                // Keep wall IDs so openings assigned to a wall stay attached.
                for index in 0..<4 {
                    updated.walls[index].width = widths[index]
                    updated.walls[index].height = height
                }
            } else {
                updated.walls = engine.fourWallRoom(length: length, width: width, height: height)
                updated.openings = updated.openings.map { var o = $0; o.wallID = nil; return o }
            }
            updated.ceilingLength = length
            updated.ceilingWidth = width
            updated.trimLength = 2 * (length + width)
        } else if !updated.walls.isEmpty {
            updated.walls = []
            updated.openings = updated.openings.map { var o = $0; o.wallID = nil; return o }
        }
        room = updated
    }

    /// Fills the room-size fields from the current walls without rewriting them.
    private func syncRoomSizeFromWalls() {
        isSyncingRoomSize = true
        defer { isSyncingRoomSize = false }
        if let rect = Self.rectangle(room.walls) {
            roomLength = rect.length
            roomWidth = rect.width
            roomHeight = rect.height
        } else if let first = room.walls.first {
            roomLength = first.width
            roomWidth = room.walls.count > 1 ? room.walls[1].width : 0
            roomHeight = first.height
        }
    }

    /// Custom walls that would be replaced if the user edits the room-size fields.
    var roomSizeWillReplaceWalls: Bool {
        measureMode == .roomSize && !room.walls.isEmpty && Self.rectangle(room.walls) == nil
    }

    /// What's still missing from the room-size fields, as a short prompt.
    var roomSizePrompt: String? {
        guard measureMode == .roomSize else { return nil }
        var missing: [String] = []
        if roomLength <= 0 { missing.append("length") }
        if roomWidth <= 0 { missing.append("width") }
        if roomHeight <= 0 { missing.append("height") }
        guard !missing.isEmpty else { return nil }
        return "Enter the room's \(ListFormatter.localizedString(byJoining: missing))."
    }

    private static func rectangle(_ walls: [Wall]) -> (length: Double, width: Double, height: Double)? {
        guard walls.count == 4 else { return nil }
        let w = walls
        let sameHeight = w.allSatisfy { abs($0.height - w[0].height) < 0.001 }
        guard sameHeight, abs(w[0].width - w[2].width) < 0.001, abs(w[1].width - w[3].width) < 0.001,
              w[0].width > 0, w[1].width > 0, w[0].height > 0 else { return nil }
        return (w[0].width, w[1].width, w[0].height)
    }

    func wallLabel(_ wall: Wall, index: Int) -> String {
        wall.name.isEmpty ? "Wall \(index + 1)" : wall.name
    }

    private func floorDimensionsFromWalls() -> (length: Double, width: Double)? {
        guard room.walls.count == 4 else { return nil }
        let w = room.walls
        guard abs(w[0].width - w[2].width) < 0.01, abs(w[1].width - w[3].width) < 0.01 else { return nil }
        return (w[0].width, w[1].width)
    }

    // MARK: LiDAR scan

    var isScanAvailable: Bool { RoomScanService.isSupported }

    func applyScan(_ captured: CapturedRoom) {
        let measured = RoomScanService.measurements(from: captured, unit: unit)
        guard !measured.walls.isEmpty else { return }
        var updated = room
        updated.walls = measured.walls
        updated.openings = measured.openings
        room = updated
        if Self.rectangle(measured.walls) == nil {
            measureMode = .walls
        } else if measureMode == .roomSize {
            syncRoomSizeFromWalls()
        } else {
            measureMode = .roomSize // didSet syncs the fields from the scanned walls
        }
    }

    // MARK: Openings

    var standardDoor: (width: Double, height: Double) { PaintCalculatorEngine.standardDoor(unit: unit) }
    var standardWindow: (width: Double, height: Double) { PaintCalculatorEngine.standardWindow(unit: unit) }

    @discardableResult
    func addStandardOpening(_ type: OpeningType) -> String? {
        let size = type == .door ? standardDoor : standardWindow
        var candidate = room.openings
        if let index = candidate.firstIndex(where: {
            $0.type == type && $0.wallID == nil && abs($0.width - size.width) < 0.001 && abs($0.height - size.height) < 0.001
        }) {
            candidate[index].count += 1
        } else {
            candidate.append(Opening(type: type, label: type == .door ? "Standard Door" : "Standard Window",
                                     width: size.width, height: size.height))
        }
        return commitOpenings(candidate)
    }

    /// Adds a custom opening. Returns an error message if it fails validation.
    @discardableResult
    func addOpening(type: OpeningType, label: String, width: Double, height: Double, count: Int, wallID: String?) -> String? {
        guard width > 0, height > 0, count > 0 else { return "Enter a width and height greater than zero." }
        let opening = Opening(type: type, label: label.trimmingCharacters(in: .whitespaces), width: width, height: height,
                              count: count, wallID: wallID)
        return commitOpenings(room.openings + [opening])
    }

    private func commitOpenings(_ candidate: [Opening]) -> String? {
        // Before any walls are measured there's nothing to validate against yet.
        if engine.grossWallArea(room.walls) > 0 {
            let validation = engine.validateDeductions(candidate, walls: room.walls)
            if let message = message(for: validation) { return message }
        }
        room.openings = candidate
        return nil
    }

    func deleteOpenings(at offsets: IndexSet) {
        room.openings.remove(atOffsets: offsets)
    }

    func deleteOpening(id: String) {
        room.openings.removeAll { $0.id == id }
    }

    /// Changes how many of a custom opening there are. Returns an error if it no longer fits.
    @discardableResult
    func setOpeningCount(id: String, to count: Int) -> String? {
        guard let index = room.openings.firstIndex(where: { $0.id == id }) else { return nil }
        if count <= 0 {
            room.openings.remove(at: index)
            return nil
        }
        var candidate = room.openings
        candidate[index].count = count
        return commitOpenings(candidate)
    }

    private func isStandard(_ opening: Opening, _ type: OpeningType) -> Bool {
        let size = type == .door ? standardDoor : standardWindow
        return opening.type == type && opening.wallID == nil
            && abs(opening.width - size.width) < 0.001 && abs(opening.height - size.height) < 0.001
    }

    /// Number of standard-size doors or windows, driven by the counters.
    func standardCount(_ type: OpeningType) -> Int {
        room.openings.filter { isStandard($0, type) }.reduce(0) { $0 + $1.count }
    }

    func removeStandardOpening(_ type: OpeningType) {
        guard let index = room.openings.lastIndex(where: { isStandard($0, type) }) else { return }
        if room.openings[index].count > 1 {
            room.openings[index].count -= 1
        } else {
            room.openings.remove(at: index)
        }
    }

    /// Openings that aren't the standard door/window counters (custom sizes, scanned).
    var customOpenings: [Opening] {
        room.openings.filter { !isStandard($0, .door) && !isStandard($0, .window) }
    }

    func standardSizeText(_ type: OpeningType) -> String {
        let size = type == .door ? standardDoor : standardWindow
        return DisplayFormat.dimensions(width: size.width, height: size.height, unit: unit) + " each"
    }

    func openingLabel(_ opening: Opening) -> String {
        opening.label.isEmpty ? opening.type.displayName : opening.label
    }

    func wallName(for id: String?) -> String? {
        guard let id, let index = room.walls.firstIndex(where: { $0.id == id }) else { return nil }
        return wallLabel(room.walls[index], index: index)
    }

    func message(for validation: DeductionValidation) -> String? {
        switch validation {
        case .valid:
            return nil
        case .exceedsGrossArea(let deduction, let gross):
            return "Deductions (\(DisplayFormat.area(deduction, unit: unit))) can't exceed the total wall area (\(DisplayFormat.area(gross, unit: unit)))."
        case .exceedsWallArea(let name, let deduction, let wallArea):
            return "Openings on \(name) (\(DisplayFormat.area(deduction, unit: unit))) are larger than the wall (\(DisplayFormat.area(wallArea, unit: unit)))."
        }
    }

    var validationMessage: String? {
        guard result.grossWallArea > 0 else { return nil }
        return message(for: result.validation)
    }

    // MARK: Coverage

    var defaultCoverage: Double { PaintCalculatorEngine.defaultCoverage(for: finish, unit: unit) }

    func resetCoverage() {
        room.coverageRate = defaultCoverage
    }

    func resetPrimerCoverage() {
        room.primerCoverageRate = PaintCalculatorEngine.defaultPrimerCoverage(unit: unit)
    }

    // MARK: Pricing

    var paintPresets: [PricingPreset] { store.presets(for: currency).filter { !$0.isPrimer } }
    var primerPresets: [PricingPreset] { store.presets(for: currency).filter(\.isPrimer) }

    func presetPriceText(_ preset: PricingPreset) -> String {
        DisplayFormat.money(price(for: preset), symbol: currency) + "/\(unit.volumeLabel)"
    }

    private func price(for preset: PricingPreset) -> Double {
        let raw = unit == .feet ? preset.avgPricePerLiter * PaintCalculatorEngine.litersPerGallon : preset.avgPricePerLiter
        return CurrencyCatalog.usesWholeUnits(currency) ? raw.rounded() : (raw * 100).rounded() / 100
    }

    func isPresetSelected(_ preset: PricingPreset) -> Bool {
        let current = preset.isPrimer ? room.primerPricePerUnit : room.userPricePerUnit
        return current > 0 && abs(current - price(for: preset)) < 0.005
    }

    func applyPreset(_ preset: PricingPreset) {
        let coverage = unit == .feet
            ? (preset.defaultCoverage * PaintCalculatorEngine.squareFeetPerSquareMeter * PaintCalculatorEngine.litersPerGallon).rounded()
            : (preset.defaultCoverage * 10).rounded() / 10
        var updated = room
        if preset.isPrimer {
            updated.primerPricePerUnit = price(for: preset)
            updated.primerCoverageRate = coverage
            updated.includePrimer = true
        } else {
            updated.userPricePerUnit = price(for: preset)
            updated.coverageRate = coverage
        }
        room = updated
    }

    var canSizes: [CanSize] { PaintCalculatorEngine.canSizes(for: unit) }

    func estimatedCanPrice(_ size: CanSize) -> Double {
        max(0, room.userPricePerUnit) * size.volume * size.bulkFactor
    }

    func canPriceOverride(for size: CanSize) -> Double {
        room.canPriceOverrides[size.id] ?? 0
    }

    func setCanPriceOverride(_ value: Double, for size: CanSize) {
        if value > 0 {
            room.canPriceOverrides[size.id] = value
        } else {
            room.canPriceOverrides.removeValue(forKey: size.id)
        }
    }

    var hasCanOverrides: Bool { !room.canPriceOverrides.isEmpty }

    var hasPrice: Bool { room.userPricePerUnit > 0 || hasCanOverrides }

    // MARK: Estimate summary

    var hasEstimate: Bool { result.hasMeasurements && result.totalPurchasedVolume > 0 }

    /// Headline purchase for the estimate bar, e.g. "2 × 1 Gallon + 1 × 1 Quart".
    var purchaseHeadline: String {
        let items = result.paintPlan.isEmpty ? result.trimPlan.items : result.paintPlan.items
        return DisplayFormat.cans(items)
    }

    /// Second line for the estimate bar, e.g. "+ primer · 2.75 gal total".
    var purchaseDetail: String {
        var parts: [String] = []
        if !result.primerPlan.isEmpty { parts.append("+ primer") }
        if !result.trimPlan.isEmpty && !result.paintPlan.isEmpty { parts.append("+ trim") }
        parts.append("\(volume(result.totalPurchasedVolume)) total")
        return parts.joined(separator: " · ")
    }

    // MARK: Display

    func money(_ value: Double) -> String { DisplayFormat.money(value, symbol: currency) }
    func area(_ value: Double) -> String { DisplayFormat.area(value, unit: unit) }
    func volume(_ value: Double) -> String { DisplayFormat.volume(value, unit: unit) }
}
