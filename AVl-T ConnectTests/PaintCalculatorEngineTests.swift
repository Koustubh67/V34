import XCTest
@testable import AVlTConnect

final class PaintCalculatorEngineTests: XCTestCase {
    private let engine = PaintCalculatorEngine()

    private func room(
        walls: [Wall],
        openings: [Opening] = [],
        coats: Int = 2,
        coverage: Double = 400,
        wastage: Double = 10,
        price: Double = 0,
        condition: SurfaceCondition = .colorChange
    ) -> Room {
        Room(
            name: "Test",
            walls: walls,
            openings: openings,
            surfaceCondition: condition,
            coats: coats,
            coverageRate: coverage,
            primerCoverageRate: 350,
            wastagePercent: wastage,
            userPricePerUnit: price
        )
    }

    // MARK: Areas & deductions

    func testFourWallRoomGrossArea() {
        let walls = engine.fourWallRoom(length: 12, width: 10, height: 9)
        XCTAssertEqual(walls.count, 4)
        XCTAssertEqual(engine.grossWallArea(walls), 396, accuracy: 1e-9)
    }

    func testNetAreaSubtractsDoorsAndWindows() {
        let walls = engine.fourWallRoom(length: 12, width: 10, height: 9)
        let openings = [
            Opening(type: .door, width: 3, height: 7),
            Opening(type: .window, width: 4, height: 3, count: 2),
        ]
        let result = engine.estimate(for: room(walls: walls, openings: openings), unit: .feet)
        XCTAssertEqual(result.deductionArea, 45, accuracy: 1e-9)
        XCTAssertEqual(result.netWallArea, 351, accuracy: 1e-9)
        XCTAssertEqual(result.validation, .valid)
    }

    func testPaintVolumeFormula() {
        // (351 × 2 / 400) × 1.10 = 1.9305 gal
        let walls = engine.fourWallRoom(length: 12, width: 10, height: 9)
        let openings = [Opening(type: .door, width: 3, height: 7), Opening(type: .window, width: 4, height: 3, count: 2)]
        let result = engine.estimate(for: room(walls: walls, openings: openings), unit: .feet)
        XCTAssertEqual(result.paintVolume, 1.9305, accuracy: 1e-9)
    }

    func testCeilingAddsToPaintableArea() {
        var r = room(walls: engine.fourWallRoom(length: 12, width: 10, height: 9))
        r.includeCeiling = true
        r.ceilingLength = 12
        r.ceilingWidth = 10
        let result = engine.estimate(for: r, unit: .feet)
        XCTAssertEqual(result.netPaintableArea, 396 + 120, accuracy: 1e-9)
    }

    func testDeductionsCannotExceedGrossArea() {
        let walls = [Wall(width: 3, height: 3)]
        let openings = [Opening(type: .door, width: 3, height: 7)]
        XCTAssertEqual(
            engine.validateDeductions(openings, walls: walls),
            .exceedsGrossArea(deduction: 21, gross: 9)
        )
        let result = engine.estimate(for: room(walls: walls, openings: openings), unit: .feet)
        XCTAssertEqual(result.netWallArea, 0)
        XCTAssertFalse(result.warnings.isEmpty)
    }

    func testDeductionsCannotExceedTheirWall() {
        let small = Wall(id: "small", name: "Small Wall", width: 2, height: 2)
        let big = Wall(id: "big", width: 20, height: 9)
        let openings = [Opening(type: .window, width: 4, height: 3, wallID: "small")]
        guard case .exceedsWallArea(let name, _, _) = engine.validateDeductions(openings, walls: [small, big]) else {
            return XCTFail("Expected a per-wall validation failure")
        }
        XCTAssertEqual(name, "Small Wall")
    }

    // MARK: Can optimizer

    func testOptimizerMatchesPRDExample() {
        // 6.4 L at ₹300/L → 1 × 4 L + 3 × 1 L (7 L) beats 2 × 4 L.
        let options = engine.canOptions(pricePerUnit: 300, overrides: [:], unit: .meters)
        let plan = engine.optimizeCans(requiredVolume: 6.4, options: options, step: 1)

        XCTAssertEqual(plan.purchasedVolume, 7, accuracy: 1e-9)
        let counts = Dictionary(uniqueKeysWithValues: plan.items.map { ($0.size.id, $0.count) })
        XCTAssertEqual(counts, ["L4": 1, "L1": 3])
        XCTAssertEqual(plan.singleSizeAlternative.first?.size.id, "L4")
        XCTAssertEqual(plan.singleSizeAlternative.first?.count, 2)
        XCTAssertGreaterThan(plan.savingsVsSingleSize, 0)
        XCTAssertEqual(plan.leftoverReductionVsSingleSize, 1, accuracy: 1e-9)
    }

    func testOptimizerAlwaysCoversRequiredVolume() {
        let metric = engine.canOptions(pricePerUnit: 250, overrides: [:], unit: .meters)
        let imperial = engine.canOptions(pricePerUnit: 40, overrides: [:], unit: .feet)
        for required in stride(from: 0.1, through: 75, by: 0.7) {
            let m = engine.optimizeCans(requiredVolume: required, options: metric, step: 1)
            XCTAssertGreaterThanOrEqual(m.purchasedVolume + 1e-9, required, "metric \(required)")
            let i = engine.optimizeCans(requiredVolume: required / 3, options: imperial, step: 0.25)
            XCTAssertGreaterThanOrEqual(i.purchasedVolume + 1e-9, required / 3, "imperial \(required)")
            XCTAssertLessThanOrEqual(m.totalCost, m.singleSizeCost + 1e-6)
        }
    }

    func testOptimizerWithoutPricesMinimizesLeftover() {
        let options = engine.canOptions(pricePerUnit: 0, overrides: [:], unit: .meters)
        let plan = engine.optimizeCans(requiredVolume: 6.4, options: options, step: 1)
        XCTAssertEqual(plan.purchasedVolume, 7, accuracy: 1e-9)
        XCTAssertEqual(plan.totalCans, 4)
        XCTAssertEqual(plan.totalCost, 0)
    }

    func testOptimizerImperialPrefersGallons() {
        // 1.9305 gal at $40/gal: 2 × 1 gal ($80) beats quarts.
        let options = engine.canOptions(pricePerUnit: 40, overrides: [:], unit: .feet)
        let plan = engine.optimizeCans(requiredVolume: 1.9305, options: options, step: 0.25)
        XCTAssertEqual(plan.items.map(\.size.id), ["gal1"])
        XCTAssertEqual(plan.items.first?.count, 2)
        XCTAssertEqual(plan.totalCost, 80, accuracy: 1e-9)
    }

    func testCanPriceOverridesAreUsed() {
        // A 10 L shelf price cheaper than 2 × 4 L + 2 × 1 L should win for 9.5 L.
        let options = engine.canOptions(pricePerUnit: 300, overrides: ["L10": 1500], unit: .meters)
        let plan = engine.optimizeCans(requiredVolume: 9.5, options: options, step: 1)
        XCTAssertEqual(plan.items.map(\.size.id), ["L10"])
        XCTAssertEqual(plan.totalCost, 1500, accuracy: 1e-9)
    }

    func testZeroVolumeProducesEmptyPlan() {
        let options = engine.canOptions(pricePerUnit: 300, overrides: [:], unit: .meters)
        XCTAssertTrue(engine.optimizeCans(requiredVolume: 0, options: options, step: 1).isEmpty)
    }

    // MARK: Coat advisor

    func testDarkToLightNeedsPrimer() {
        let condition = engine.suggestedCondition(originalHex: "#2F4A3A", targetHex: "#F4F1EA")
        XCTAssertEqual(condition, .darkToLight)
        let advice = engine.coatAdvice(condition: .darkToLight, originalHex: "#2F4A3A", targetHex: "#F4F1EA")
        XCTAssertTrue(advice.primerRequired)
        XCTAssertEqual(advice.recommendedCoats, 3)
    }

    func testSameColorRefresh() {
        XCTAssertEqual(engine.suggestedCondition(originalHex: "#A3B18A", targetHex: "#A4B28B"), .sameColorRefresh)
        let advice = engine.coatAdvice(condition: .sameColorRefresh, originalHex: "#A3B18A", targetHex: "#A4B28B")
        XCTAssertFalse(advice.primerRequired)
        XCTAssertEqual(advice.recommendedCoats, 1)
    }

    func testFreshPlasterReducesCoverage() {
        let walls = [Wall(width: 10, height: 10)]
        let result = engine.estimate(for: room(walls: walls, condition: .freshPlaster), unit: .feet)
        XCTAssertEqual(result.effectiveCoverage, 400 * 0.82, accuracy: 1e-9)
        XCTAssertTrue(engine.coatAdvice(condition: .freshPlaster).primerRequired)
    }

    // MARK: Project summary

    func testSameColorRoomsAreCombined() {
        let viz = WallVisualization(selectedHex: "#A3B18A", shadeName: "Sage Green", finishType: .eggshell)
        // 30 m² × 1 coat / 10 m²/L = 3 L each, no wastage.
        var a = room(walls: [Wall(width: 10, height: 3)], coats: 1, coverage: 10, wastage: 0, price: 300)
        a.visualization = viz
        var b = a
        b.id = "b"
        b.name = "Second"
        let project = Project(name: "P", currencySymbol: "₹", unitSystem: .meters, rooms: [a, b])

        let summary = engine.summary(for: project)
        XCTAssertEqual(summary.shoppingList.count, 1)
        XCTAssertEqual(summary.shoppingList[0].requiredVolume, 6, accuracy: 1e-9)
        XCTAssertEqual(summary.grandTotal, 1800, accuracy: 1e-6)   // 2 × (3 × 1 L)
        XCTAssertLessThan(summary.combinedTotal, summary.grandTotal) // 1 × 4 L + 2 × 1 L
        XCTAssertGreaterThan(summary.combinedSavings, 0)
    }
}

final class DatabaseCodingTests: XCTestCase {
    func testRoomRoundTrip() throws {
        let room = Room(
            id: "room-1",
            name: "Kitchen",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            visualization: WallVisualization(selectedHex: "#C2693E", shadeName: "Terracotta", finishType: .satin),
            walls: [Wall(id: "w1", name: "Wall 1", width: 3.5, height: 2.7)],
            openings: [Opening(id: "o1", type: .window, width: 1.2, height: 0.9, count: 2, wallID: "w1")],
            coverageRate: 10,
            primerCoverageRate: 9.5,
            userPricePerUnit: 320,
            canPriceOverrides: ["L4": 1200]
        )
        let encoded = try DatabaseCoding.encode(room)
        let decoded = try DatabaseCoding.decode(Room.self, from: encoded)
        XCTAssertEqual(decoded, room)
    }

    func testDecodesRealtimeDatabaseShapeWithMissingArrays() {
        // RTDB drops empty arrays and maps; rooms are keyed by ID under the project.
        let value: [String: Any] = [
            "p1": [
                "name": "Bedroom Makeover",
                "currencySymbol": "$",
                "unitSystem": "ft",
                "createdAt": 1_700_000_000_000.0,
                "updatedAt": 1_700_000_100_000.0,
                "rooms": [
                    "r1": [
                        "name": "Master Bedroom",
                        "createdAt": 1_700_000_000_000.0,
                        "walls": [["id": "w1", "width": 12, "height": 9]],
                        "coats": 2,
                        "includePrimer": true,
                        "coverageRate": 400,
                        "wastagePercent": 10,
                    ] as [String: Any],
                ],
            ] as [String: Any],
        ]
        let projects = RealtimeDatabaseRepository.decodeProjects(value)
        XCTAssertEqual(projects.count, 1)
        XCTAssertEqual(projects[0].id, "p1")
        XCTAssertEqual(projects[0].rooms.count, 1)
        let room = projects[0].rooms[0]
        XCTAssertEqual(room.id, "r1")
        XCTAssertEqual(room.walls.first?.width, 12)
        XCTAssertEqual(room.openings, [])
        XCTAssertTrue(room.includePrimer)
        XCTAssertEqual(room.canPriceOverrides, [:])
    }
}
