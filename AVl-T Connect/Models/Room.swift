import Foundation

/// Wall surface condition, used by the coat & primer advisor.
enum SurfaceCondition: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case sameColorRefresh
    case colorChange
    case darkToLight
    case freshPlaster

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sameColorRefresh: return "Same-Color Refresh"
        case .colorChange: return "New Color"
        case .darkToLight: return "Dark to Light"
        case .freshPlaster: return "Fresh Plaster / Unpainted"
        }
    }
}

/// A room inside a project, with its walls, deductions and paint settings.
struct Room: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: String
    var name: String
    var createdAt: Date
    var visualization: WallVisualization?

    var walls: [Wall]
    var openings: [Opening]

    var includeCeiling: Bool
    var ceilingLength: Double
    var ceilingWidth: Double

    var includeTrim: Bool
    /// Linear length of baseboards / trim, in the project's length unit.
    var trimLength: Double
    /// Visible trim height, in the project's length unit.
    var trimHeight: Double

    var surfaceCondition: SurfaceCondition
    var coats: Int
    var includePrimer: Bool
    /// Finish paint coverage per volume unit (sq ft/gal or m²/L).
    var coverageRate: Double
    var primerCoverageRate: Double
    /// Safety margin in percent, e.g. 10 means +10 %.
    var wastagePercent: Double

    /// Price per liter (meters) or per gallon (feet) entered by the user.
    var userPricePerUnit: Double
    var primerPricePerUnit: Double
    /// Optional exact shelf prices per can, keyed by `CanSize.id`.
    var canPriceOverrides: [String: Double]

    init(
        id: String = UUID().uuidString,
        name: String,
        createdAt: Date = Date(),
        visualization: WallVisualization? = nil,
        walls: [Wall] = [],
        openings: [Opening] = [],
        includeCeiling: Bool = false,
        ceilingLength: Double = 0,
        ceilingWidth: Double = 0,
        includeTrim: Bool = false,
        trimLength: Double = 0,
        trimHeight: Double = 0,
        surfaceCondition: SurfaceCondition = .colorChange,
        coats: Int = 2,
        includePrimer: Bool = false,
        coverageRate: Double,
        primerCoverageRate: Double,
        wastagePercent: Double = 10,
        userPricePerUnit: Double = 0,
        primerPricePerUnit: Double = 0,
        canPriceOverrides: [String: Double] = [:]
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.visualization = visualization
        self.walls = walls
        self.openings = openings
        self.includeCeiling = includeCeiling
        self.ceilingLength = ceilingLength
        self.ceilingWidth = ceilingWidth
        self.includeTrim = includeTrim
        self.trimLength = trimLength
        self.trimHeight = trimHeight
        self.surfaceCondition = surfaceCondition
        self.coats = coats
        self.includePrimer = includePrimer
        self.coverageRate = coverageRate
        self.primerCoverageRate = primerCoverageRate
        self.wastagePercent = wastagePercent
        self.userPricePerUnit = userPricePerUnit
        self.primerPricePerUnit = primerPricePerUnit
        self.canPriceOverrides = canPriceOverrides
    }

    /// Realtime Database drops empty arrays and maps, so every field decodes with a default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Room"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        visualization = try? c.decodeIfPresent(WallVisualization.self, forKey: .visualization)
        walls = (try? c.decodeIfPresent([Wall].self, forKey: .walls)) ?? []
        openings = (try? c.decodeIfPresent([Opening].self, forKey: .openings)) ?? []
        includeCeiling = try c.decodeIfPresent(Bool.self, forKey: .includeCeiling) ?? false
        ceilingLength = try c.decodeIfPresent(Double.self, forKey: .ceilingLength) ?? 0
        ceilingWidth = try c.decodeIfPresent(Double.self, forKey: .ceilingWidth) ?? 0
        includeTrim = try c.decodeIfPresent(Bool.self, forKey: .includeTrim) ?? false
        trimLength = try c.decodeIfPresent(Double.self, forKey: .trimLength) ?? 0
        trimHeight = try c.decodeIfPresent(Double.self, forKey: .trimHeight) ?? 0
        surfaceCondition = (try? c.decodeIfPresent(SurfaceCondition.self, forKey: .surfaceCondition)) ?? .colorChange
        coats = try c.decodeIfPresent(Int.self, forKey: .coats) ?? 2
        includePrimer = try c.decodeIfPresent(Bool.self, forKey: .includePrimer) ?? false
        coverageRate = try c.decodeIfPresent(Double.self, forKey: .coverageRate) ?? 0
        primerCoverageRate = try c.decodeIfPresent(Double.self, forKey: .primerCoverageRate) ?? 0
        wastagePercent = try c.decodeIfPresent(Double.self, forKey: .wastagePercent) ?? 10
        userPricePerUnit = try c.decodeIfPresent(Double.self, forKey: .userPricePerUnit) ?? 0
        primerPricePerUnit = try c.decodeIfPresent(Double.self, forKey: .primerPricePerUnit) ?? 0
        canPriceOverrides = (try? c.decodeIfPresent([String: Double].self, forKey: .canPriceOverrides)) ?? [:]
    }
}
