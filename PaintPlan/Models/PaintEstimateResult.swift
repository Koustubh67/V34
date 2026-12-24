import Foundation

/// A standard retail container size.
struct CanSize: Identifiable, Hashable, Sendable {
    /// Stable key, safe for Realtime Database keys (no dots).
    var id: String
    var label: String
    /// Volume in the project's volume unit (liters or US gallons).
    var volume: Double
    /// Typical price multiplier vs. the per-unit price (bigger cans are cheaper per unit).
    var bulkFactor: Double
}

/// A can size with its resolved price.
struct CanOption: Hashable, Sendable {
    var size: CanSize
    var price: Double
}

struct CanPlanItem: Hashable, Sendable, Identifiable {
    var size: CanSize
    var count: Int
    var unitPrice: Double
    var id: String { size.id }
    var subtotal: Double { Double(count) * unitPrice }
}

/// The cheapest combination of retail cans covering a required volume.
struct CanPlan: Hashable, Sendable {
    var items: [CanPlanItem]
    var requiredVolume: Double
    var purchasedVolume: Double
    var totalCost: Double
    /// Naive plan rounding up with one standard can size, for the "instead of…" comparison.
    var singleSizeAlternative: [CanPlanItem]
    var singleSizeCost: Double
    var singleSizeVolume: Double

    var leftoverVolume: Double { max(0, purchasedVolume - requiredVolume) }
    var totalCans: Int { items.reduce(0) { $0 + $1.count } }
    var savingsVsSingleSize: Double { max(0, singleSizeCost - totalCost) }
    var leftoverReductionVsSingleSize: Double { max(0, singleSizeVolume - purchasedVolume) }
    var isEmpty: Bool { items.isEmpty }

    static let empty = CanPlan(
        items: [], requiredVolume: 0, purchasedVolume: 0, totalCost: 0,
        singleSizeAlternative: [], singleSizeCost: 0, singleSizeVolume: 0
    )
}

/// Output of the coat & primer advisor.
struct CoatAdvice: Hashable, Sendable {
    var condition: SurfaceCondition
    var recommendedCoats: Int
    var minCoats: Int
    var maxCoats: Int
    var primerRequired: Bool
    /// Multiplier applied to coverage, e.g. 0.82 for absorbent fresh plaster.
    var coverageMultiplier: Double
    var headline: String
    var detail: String
}

enum DeductionValidation: Hashable, Sendable {
    case valid
    case exceedsGrossArea(deduction: Double, gross: Double)
    case exceedsWallArea(wallName: String, deduction: Double, wallArea: Double)

    var isValid: Bool { self == .valid }
}

/// Full estimate for one room.
struct PaintEstimateResult: Hashable, Sendable {
    var grossWallArea: Double
    var deductionArea: Double
    var netWallArea: Double
    var ceilingArea: Double
    /// Walls + ceiling, painted with the finish paint.
    var netPaintableArea: Double
    var trimArea: Double

    var coats: Int
    var effectiveCoverage: Double
    var wastagePercent: Double

    var paintVolume: Double
    var trimVolume: Double
    var primerVolume: Double

    var paintPlan: CanPlan
    var trimPlan: CanPlan
    var primerPlan: CanPlan

    var validation: DeductionValidation
    var warnings: [String]

    var basePaintCost: Double { paintPlan.totalCost + trimPlan.totalCost }
    var primerCost: Double { primerPlan.totalCost }
    var totalCost: Double { basePaintCost + primerCost }
    var totalRequiredVolume: Double { paintVolume + trimVolume + primerVolume }
    var totalPurchasedVolume: Double {
        paintPlan.purchasedVolume + trimPlan.purchasedVolume + primerPlan.purchasedVolume
    }
    var hasMeasurements: Bool { netPaintableArea > 0 || trimArea > 0 }

    static let empty = PaintEstimateResult(
        grossWallArea: 0, deductionArea: 0, netWallArea: 0, ceilingArea: 0,
        netPaintableArea: 0, trimArea: 0, coats: 0, effectiveCoverage: 0, wastagePercent: 0,
        paintVolume: 0, trimVolume: 0, primerVolume: 0,
        paintPlan: .empty, trimPlan: .empty, primerPlan: .empty,
        validation: .valid, warnings: []
    )
}

/// A room and its estimate, for project-level summaries.
struct RoomEstimateLine: Identifiable, Hashable, Sendable {
    var room: Room
    var result: PaintEstimateResult
    var id: String { room.id }
}

/// Rooms sharing a color + finish, bought together as one combined can plan.
struct ShoppingGroup: Identifiable, Hashable, Sendable {
    var id: String
    var title: String
    var hex: String?
    var finish: FinishType?
    var isPrimer: Bool
    var roomNames: [String]
    var requiredVolume: Double
    var plan: CanPlan
}

struct ProjectEstimateSummary: Hashable, Sendable {
    var lines: [RoomEstimateLine]
    var shoppingList: [ShoppingGroup]

    var totalNetArea: Double { lines.reduce(0) { $0 + $1.result.netPaintableArea + $1.result.trimArea } }
    var totalRequiredVolume: Double { lines.reduce(0) { $0 + $1.result.totalRequiredVolume } }
    var primerCost: Double { lines.reduce(0) { $0 + $1.result.primerCost } }
    var basePaintCost: Double { lines.reduce(0) { $0 + $1.result.basePaintCost } }
    /// Sum of room-level subtotals (each room bought separately).
    var grandTotal: Double { primerCost + basePaintCost }
    /// Cost if same-color rooms are bought together.
    var combinedTotal: Double { shoppingList.reduce(0) { $0 + $1.plan.totalCost } }
    var combinedPurchasedVolume: Double { shoppingList.reduce(0) { $0 + $1.plan.purchasedVolume } }
    var combinedSavings: Double { max(0, grandTotal - combinedTotal) }
}

/// Market-average price tier, from `appConfig/pricingPresets` or the bundled fallback.
struct PricingPreset: Identifiable, Codable, Hashable, Sendable {
    var tierName: String
    var finish: String
    /// Price per liter in `currencySymbol`.
    var avgPricePerLiter: Double
    /// Coverage in m² per liter.
    var defaultCoverage: Double
    var currencySymbol: String

    var id: String { "\(currencySymbol)-\(tierName)" }
    var isPrimer: Bool { finish.lowercased() == "primer" }
}
