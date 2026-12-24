import Foundation

/// Deterministic paint math: areas, deductions, coat advice, volumes and can-size optimization.
/// Pure value type with no I/O, so it is fully unit-testable.
struct PaintCalculatorEngine: Sendable {
    static let litersPerGallon = 3.785411784
    static let squareFeetPerSquareMeter = 10.763910417
    static let feetPerMeter = 3.280839895

    init() {}

    // MARK: - Defaults

    static func defaultCoverage(for finish: FinishType, unit: UnitSystem) -> Double {
        switch (finish, unit) {
        case (.matte, .feet): return 400
        case (.eggshell, .feet): return 375
        case (.satin, .feet): return 360
        case (.semiGloss, .feet): return 350
        case (.matte, .meters): return 11
        case (.eggshell, .meters): return 10.5
        case (.satin, .meters): return 10
        case (.semiGloss, .meters): return 9.5
        }
    }

    static func defaultPrimerCoverage(unit: UnitSystem) -> Double {
        unit == .feet ? 350 : 9.5
    }

    /// Retail container sizes. Bigger cans carry a typical bulk discount.
    static func canSizes(for unit: UnitSystem) -> [CanSize] {
        switch unit {
        case .meters:
            return [
                CanSize(id: "L20", label: "20 L", volume: 20, bulkFactor: 0.84),
                CanSize(id: "L10", label: "10 L", volume: 10, bulkFactor: 0.88),
                CanSize(id: "L4", label: "4 L", volume: 4, bulkFactor: 0.93),
                CanSize(id: "L1", label: "1 L", volume: 1, bulkFactor: 1.0),
            ]
        case .feet:
            return [
                CanSize(id: "gal5", label: "5 Gallon", volume: 5, bulkFactor: 0.85),
                CanSize(id: "gal1", label: "1 Gallon", volume: 1, bulkFactor: 1.0),
                CanSize(id: "qt1", label: "1 Quart", volume: 0.25, bulkFactor: 1.2),
            ]
        }
    }

    /// Smallest volume step that every can size is an integer multiple of.
    static func volumeStep(for unit: UnitSystem) -> Double {
        unit == .feet ? 0.25 : 1
    }

    static func standardDoor(unit: UnitSystem) -> (width: Double, height: Double) {
        unit == .feet ? (3, 7) : (0.9, 2.1)
    }

    static func standardWindow(unit: UnitSystem) -> (width: Double, height: Double) {
        unit == .feet ? (4, 3) : (1.2, 0.9)
    }

    static func defaultWallHeight(unit: UnitSystem) -> Double {
        unit == .feet ? 9 : 2.75
    }

    static func defaultTrimHeight(unit: UnitSystem) -> Double {
        unit == .feet ? 0.33 : 0.1
    }

    static func makeRoom(name: String, unit: UnitSystem, finish: FinishType = .matte) -> Room {
        Room(
            name: name,
            coverageRate: defaultCoverage(for: finish, unit: unit),
            primerCoverageRate: defaultPrimerCoverage(unit: unit)
        )
    }

    // MARK: - Areas

    func grossWallArea(_ walls: [Wall]) -> Double {
        walls.reduce(0) { $0 + max(0, $1.width) * max(0, $1.height) }
    }

    func deductionArea(_ openings: [Opening]) -> Double {
        openings.reduce(0) { $0 + max(0, $1.width) * max(0, $1.height) * Double(max(0, $1.count)) }
    }

    func ceilingArea(_ room: Room) -> Double {
        room.includeCeiling ? max(0, room.ceilingLength) * max(0, room.ceilingWidth) : 0
    }

    func trimArea(_ room: Room) -> Double {
        room.includeTrim ? max(0, room.trimLength) * max(0, room.trimHeight) : 0
    }

    /// Total deductions may not exceed gross wall area, and wall-assigned
    /// deductions may not exceed their wall.
    func validateDeductions(_ openings: [Opening], walls: [Wall]) -> DeductionValidation {
        let tolerance = 1e-9
        for (index, wall) in walls.enumerated() {
            let onWall = deductionArea(openings.filter { $0.wallID == wall.id })
            let wallArea = max(0, wall.width) * max(0, wall.height)
            if onWall > wallArea + tolerance {
                let name = wall.name.isEmpty ? "Wall \(index + 1)" : wall.name
                return .exceedsWallArea(wallName: name, deduction: onWall, wallArea: wallArea)
            }
        }
        let gross = grossWallArea(walls)
        let total = deductionArea(openings)
        if total > gross + tolerance {
            return .exceedsGrossArea(deduction: total, gross: gross)
        }
        return .valid
    }

    /// Standard 4-wall rectangular room: two walls of `length`, two of `width`.
    func fourWallRoom(length: Double, width: Double, height: Double) -> [Wall] {
        [
            Wall(name: "Wall 1", width: length, height: height),
            Wall(name: "Wall 2", width: width, height: height),
            Wall(name: "Wall 3", width: length, height: height),
            Wall(name: "Wall 4", width: width, height: height),
        ]
    }

    // MARK: - Coat & primer advisor

    /// Suggests a surface condition from the existing wall color and the new color.
    func suggestedCondition(originalHex: String?, targetHex: String?) -> SurfaceCondition? {
        guard let originalHex, let targetHex,
              let from = ColorMath.lab(fromHex: originalHex),
              let to = ColorMath.lab(fromHex: targetHex) else { return nil }
        let delta = ColorMath.deltaE(from, to)
        if delta < 8 { return .sameColorRefresh }
        if from.l < 50 && to.l - from.l >= 25 { return .darkToLight }
        return .colorChange
    }

    func coatAdvice(condition: SurfaceCondition, originalHex: String? = nil, targetHex: String? = nil) -> CoatAdvice {
        var delta: Double?
        var lightnessGain: Double?
        if let originalHex, let targetHex,
           let from = ColorMath.lab(fromHex: originalHex),
           let to = ColorMath.lab(fromHex: targetHex) {
            delta = ColorMath.deltaE(from, to)
            lightnessGain = to.l - from.l
        }

        switch condition {
        case .sameColorRefresh:
            let coats = (delta ?? .infinity) < 3 ? 1 : 2
            return CoatAdvice(
                condition: condition, recommendedCoats: coats, minCoats: 1, maxCoats: 2,
                primerRequired: false, coverageMultiplier: 1,
                headline: "\(coats) coat\(coats == 1 ? "" : "s"), no primer",
                detail: "Refreshing the same color only needs 1–2 finish coats."
            )
        case .colorChange:
            return CoatAdvice(
                condition: condition, recommendedCoats: 2, minCoats: 2, maxCoats: 3,
                primerRequired: false, coverageMultiplier: 1,
                headline: "2 coats, no primer",
                detail: "A new shade of similar depth usually needs 2 finish coats for even color."
            )
        case .darkToLight:
            let coats = (lightnessGain ?? 0) > 45 ? 3 : 2
            return CoatAdvice(
                condition: condition, recommendedCoats: coats, minCoats: 2, maxCoats: 3,
                primerRequired: true, coverageMultiplier: 1,
                headline: "1 primer + \(coats) coats",
                detail: "Going from a dark wall to a lighter color needs a primer so the old color doesn't show through."
            )
        case .freshPlaster:
            return CoatAdvice(
                condition: condition, recommendedCoats: 2, minCoats: 2, maxCoats: 3,
                primerRequired: true, coverageMultiplier: 0.82,
                headline: "1 primer + 2 coats, −18% coverage",
                detail: "Fresh plaster and bare drywall absorb paint, so coverage drops 15–20% and a primer coat is required."
            )
        }
    }

    // MARK: - Estimate

    func estimate(for room: Room, unit: UnitSystem) -> PaintEstimateResult {
        var warnings: [String] = []

        let gross = grossWallArea(room.walls)
        let deductions = deductionArea(room.openings)
        let validation = validateDeductions(room.openings, walls: room.walls)
        switch validation {
        case .valid: break
        case .exceedsGrossArea:
            warnings.append("Doors and windows add up to more than the wall area. Check the deductions.")
        case .exceedsWallArea(let name, _, _):
            warnings.append("Openings on \(name) are larger than the wall itself.")
        }

        let netWall = max(0, gross - deductions)
        let ceiling = ceilingArea(room)
        let netPaintable = netWall + ceiling
        let trim = trimArea(room)

        let advice = coatAdvice(condition: room.surfaceCondition)
        let coats = min(max(room.coats, 1), 10)
        let wastageFactor = 1 + max(0, room.wastagePercent) / 100
        let effectiveCoverage = max(0, room.coverageRate) * advice.coverageMultiplier
        let primerCoverage = max(0, room.primerCoverageRate) * advice.coverageMultiplier

        if room.walls.isEmpty && !room.includeCeiling && !room.includeTrim {
            warnings.append("Add walls to calculate paint.")
        }
        if effectiveCoverage <= 0 && netPaintable + trim > 0 {
            warnings.append("Coverage rate must be greater than zero.")
        }
        if room.includePrimer && primerCoverage <= 0 && netPaintable > 0 {
            warnings.append("Primer coverage must be greater than zero.")
        }

        func volume(area: Double, coats: Int, coverage: Double) -> Double {
            guard area > 0, coverage > 0 else { return 0 }
            return area * Double(coats) / coverage * wastageFactor
        }

        let paintVolume = volume(area: netPaintable, coats: coats, coverage: effectiveCoverage)
        let trimVolume = volume(area: trim, coats: coats, coverage: effectiveCoverage)
        let primerVolume = room.includePrimer ? volume(area: netPaintable, coats: 1, coverage: primerCoverage) : 0

        let step = Self.volumeStep(for: unit)
        let paintOptions = canOptions(pricePerUnit: room.userPricePerUnit, overrides: room.canPriceOverrides, unit: unit)
        let primerOptions = canOptions(pricePerUnit: room.primerPricePerUnit, overrides: [:], unit: unit)

        return PaintEstimateResult(
            grossWallArea: gross,
            deductionArea: deductions,
            netWallArea: netWall,
            ceilingArea: ceiling,
            netPaintableArea: netPaintable,
            trimArea: trim,
            coats: coats,
            effectiveCoverage: effectiveCoverage,
            wastagePercent: max(0, room.wastagePercent),
            paintVolume: paintVolume,
            trimVolume: trimVolume,
            primerVolume: primerVolume,
            paintPlan: optimizeCans(requiredVolume: paintVolume, options: paintOptions, step: step),
            trimPlan: optimizeCans(requiredVolume: trimVolume, options: paintOptions, step: step),
            primerPlan: optimizeCans(requiredVolume: primerVolume, options: primerOptions, step: step),
            validation: validation,
            warnings: warnings
        )
    }

    // MARK: - Can-size optimizer

    func canOptions(pricePerUnit: Double, overrides: [String: Double], unit: UnitSystem) -> [CanOption] {
        Self.canSizes(for: unit).map { size in
            if let override = overrides[size.id], override > 0 {
                return CanOption(size: size, price: override)
            }
            return CanOption(size: size, price: max(0, pricePerUnit) * size.volume * size.bulkFactor)
        }
    }

    /// Finds the cheapest combination of cans whose total volume covers `requiredVolume`.
    /// Ties are broken by least leftover paint, then by fewest cans. Counts always round up.
    func optimizeCans(requiredVolume: Double, options: [CanOption], step: Double) -> CanPlan {
        guard requiredVolume > 1e-9, !options.isEmpty, step > 0 else {
            return CanPlan(
                items: [], requiredVolume: max(0, requiredVolume), purchasedVolume: 0, totalCost: 0,
                singleSizeAlternative: [], singleSizeCost: 0, singleSizeVolume: 0
            )
        }

        let units = options.map { max(1, Int(($0.size.volume / step).rounded())) }
        let needed = max(1, Int((requiredVolume / step - 1e-9).rounded(.up)))
        let maxUnit = units.max() ?? 1
        let limit = needed + maxUnit

        var counts = Array(repeating: 0, count: options.count)

        if limit <= 400_000 {
            var cost = [Double](repeating: .infinity, count: limit + 1)
            var cans = [Int](repeating: .max, count: limit + 1)
            var choice = [Int](repeating: -1, count: limit + 1)
            cost[0] = 0
            cans[0] = 0

            for v in 1...limit {
                for i in options.indices {
                    let u = units[i]
                    guard u <= v, cost[v - u].isFinite else { continue }
                    let c = cost[v - u] + options[i].price
                    let n = cans[v - u] + 1
                    if Self.isLess(c, cost[v]) || (Self.isEqual(c, cost[v]) && n < cans[v]) {
                        cost[v] = c
                        cans[v] = n
                        choice[v] = i
                    }
                }
            }

            var best = -1
            for v in needed...limit where cost[v].isFinite {
                if best < 0 || Self.isLess(cost[v], cost[best]) { best = v }
            }

            var v = best
            while v > 0, choice[v] >= 0 {
                let i = choice[v]
                counts[i] += 1
                v -= units[i]
            }
        } else {
            // Absurdly large volumes: fall back to the largest can only.
            let largest = units.indices.max { units[$0] < units[$1] } ?? 0
            counts[largest] = Int((Double(needed) / Double(units[largest])).rounded(.up))
        }

        let items = makeItems(counts: counts, options: options)
        let single = bestSingleSize(needed: needed, units: units, options: options)

        return CanPlan(
            items: items,
            requiredVolume: requiredVolume,
            purchasedVolume: items.reduce(0) { $0 + Double($1.count) * $1.size.volume },
            totalCost: items.reduce(0) { $0 + $1.subtotal },
            singleSizeAlternative: single.items,
            singleSizeCost: single.cost,
            singleSizeVolume: single.volume
        )
    }

    private func makeItems(counts: [Int], options: [CanOption]) -> [CanPlanItem] {
        options.indices
            .filter { counts[$0] > 0 }
            .map { CanPlanItem(size: options[$0].size, count: counts[$0], unitPrice: options[$0].price) }
            .sorted { $0.size.volume > $1.size.volume }
    }

    /// The plan a typical shopper picks: round up using the largest can that isn't bigger
    /// than the job (e.g. 6.4 L → 2 × 4 L). Used for the "instead of…" savings comparison.
    private func bestSingleSize(needed: Int, units: [Int], options: [CanOption]) -> (items: [CanPlanItem], cost: Double, volume: Double) {
        guard !options.isEmpty else { return ([], 0, 0) }
        let fitting = options.indices.filter { units[$0] <= needed }
        let index = fitting.max { units[$0] < units[$1] }
            ?? options.indices.min { units[$0] < units[$1] }!
        let n = Int((Double(needed) / Double(units[index])).rounded(.up))
        let item = CanPlanItem(size: options[index].size, count: n, unitPrice: options[index].price)
        return ([item], item.subtotal, Double(n) * options[index].size.volume)
    }

    private static func tolerance(_ value: Double) -> Double { 1e-7 * max(1, abs(value)) }

    private static func isLess(_ a: Double, _ b: Double) -> Bool {
        guard b.isFinite else { return a.isFinite }
        guard a.isFinite else { return false }
        return a < b - tolerance(b)
    }

    private static func isEqual(_ a: Double, _ b: Double) -> Bool {
        guard a.isFinite, b.isFinite else { return false }
        return abs(a - b) <= tolerance(b)
    }

    // MARK: - Project summary

    func summary(for project: Project) -> ProjectEstimateSummary {
        let unit = project.unitSystem
        let step = Self.volumeStep(for: unit)
        let lines = project.rooms.map { RoomEstimateLine(room: $0, result: estimate(for: $0, unit: unit)) }

        // Group finish paint by color + finish so same-color rooms are bought together.
        var paintGroups: [(key: String, lines: [RoomEstimateLine])] = []
        for line in lines where line.result.paintVolume > 0 {
            let key = Self.colorKey(line.room.visualization)
            if let index = paintGroups.firstIndex(where: { $0.key == key }) {
                paintGroups[index].lines.append(line)
            } else {
                paintGroups.append((key, [line]))
            }
        }

        var shopping: [ShoppingGroup] = paintGroups.map { group in
            let first = group.lines[0].room
            let required = group.lines.reduce(0) { $0 + $1.result.paintVolume }
            let options = canOptions(pricePerUnit: first.userPricePerUnit, overrides: first.canPriceOverrides, unit: unit)
            let viz = first.visualization
            let hex = viz.flatMap { ColorMath.normalizedHex($0.selectedHex) }
            let shade: String
            if let hex {
                shade = (viz?.shadeName).flatMap { $0.isEmpty ? nil : $0 } ?? hex
            } else {
                shade = "Wall paint (color not chosen)"
            }
            let title = viz.map { "\(shade) · \($0.finishType.displayName)" } ?? shade
            return ShoppingGroup(
                id: "paint-\(group.key)",
                title: title,
                hex: hex,
                finish: viz?.finishType,
                isPrimer: false,
                roomNames: group.lines.map(\.room.name),
                requiredVolume: required,
                plan: optimizeCans(requiredVolume: required, options: options, step: step)
            )
        }

        let trimLines = lines.filter { $0.result.trimVolume > 0 }
        if let first = trimLines.first?.room {
            let required = trimLines.reduce(0) { $0 + $1.result.trimVolume }
            let options = canOptions(pricePerUnit: first.userPricePerUnit, overrides: first.canPriceOverrides, unit: unit)
            shopping.append(ShoppingGroup(
                id: "trim", title: "Trim & Baseboards", hex: nil, finish: nil, isPrimer: false,
                roomNames: trimLines.map(\.room.name), requiredVolume: required,
                plan: optimizeCans(requiredVolume: required, options: options, step: step)
            ))
        }

        let primerLines = lines.filter { $0.result.primerVolume > 0 }
        if let first = primerLines.first?.room {
            let required = primerLines.reduce(0) { $0 + $1.result.primerVolume }
            let options = canOptions(pricePerUnit: first.primerPricePerUnit, overrides: [:], unit: unit)
            shopping.append(ShoppingGroup(
                id: "primer", title: "Primer", hex: nil, finish: nil, isPrimer: true,
                roomNames: primerLines.map(\.room.name), requiredVolume: required,
                plan: optimizeCans(requiredVolume: required, options: options, step: step)
            ))
        }

        return ProjectEstimateSummary(lines: lines, shoppingList: shopping)
    }

    private static func colorKey(_ viz: WallVisualization?) -> String {
        guard let viz else { return "none" }
        let hex = ColorMath.normalizedHex(viz.selectedHex) ?? "none"
        return "\(hex)-\(viz.finishType.rawValue)"
    }
}
