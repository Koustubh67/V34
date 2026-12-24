import Foundation

/// Presentation formatting for numbers, areas, volumes and money.
enum DisplayFormat {
    private static let decimalFormatters: [Int: NumberFormatter] = {
        var result: [Int: NumberFormatter] = [:]
        for digits in 0...3 {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.minimumFractionDigits = 0
            f.maximumFractionDigits = digits
            result[digits] = f
        }
        return result
    }()

    private static let moneyFormatters: [Int: NumberFormatter] = {
        var result: [Int: NumberFormatter] = [:]
        for digits in [0, 2] {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.minimumFractionDigits = digits
            f.maximumFractionDigits = digits
            result[digits] = f
        }
        return result
    }()

    static func number(_ value: Double, maxFractionDigits: Int = 1) -> String {
        let f = decimalFormatters[min(max(maxFractionDigits, 0), 3)]!
        return f.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func length(_ value: Double, unit: UnitSystem) -> String {
        "\(number(value, maxFractionDigits: 2)) \(unit.lengthLabel)"
    }

    static func area(_ value: Double, unit: UnitSystem) -> String {
        "\(number(value, maxFractionDigits: 1)) \(unit.areaLabel)"
    }

    static func volume(_ value: Double, unit: UnitSystem) -> String {
        "\(number(value, maxFractionDigits: 2)) \(unit.volumeLabel)"
    }

    static func money(_ value: Double, symbol: String) -> String {
        let digits = CurrencyCatalog.usesWholeUnits(symbol) ? 0 : 2
        let f = moneyFormatters[digits]!
        return symbol + (f.string(from: NSNumber(value: value)) ?? "\(value)")
    }

    static func dimensions(width: Double, height: Double, unit: UnitSystem) -> String {
        "\(number(width, maxFractionDigits: 2)) × \(number(height, maxFractionDigits: 2)) \(unit.lengthLabel)"
    }

    /// "1 × 4 L + 3 × 1 L"
    static func cans(_ items: [CanPlanItem]) -> String {
        guard !items.isEmpty else { return "—" }
        return items.map { "\($0.count) × \($0.size.label)" }.joined(separator: " + ")
    }

    static func date(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
