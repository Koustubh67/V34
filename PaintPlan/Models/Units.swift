import Foundation

/// Measurement system chosen per project. Feet projects use sq ft + US gallons,
/// meter projects use m² + liters.
enum UnitSystem: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case feet = "ft"
    case meters = "m"

    var id: String { rawValue }

    var displayName: String { self == .feet ? "Feet" : "Meters" }
    var lengthLabel: String { self == .feet ? "ft" : "m" }
    var areaLabel: String { self == .feet ? "sq ft" : "m²" }
    var volumeLabel: String { self == .feet ? "gal" : "L" }
    var volumeName: String { self == .feet ? "gallon" : "liter" }
    var coverageLabel: String { self == .feet ? "sq ft/gal" : "m²/L" }
}

enum CurrencyCatalog {
    static let supportedSymbols = ["₹", "$", "€", "£", "A$", "C$", "AED", "R", "¥"]

    static func name(for symbol: String) -> String {
        switch symbol {
        case "₹": return "Indian Rupee"
        case "$": return "US Dollar"
        case "€": return "Euro"
        case "£": return "British Pound"
        case "A$": return "Australian Dollar"
        case "C$": return "Canadian Dollar"
        case "AED": return "UAE Dirham"
        case "R": return "South African Rand"
        case "¥": return "Japanese Yen"
        default: return symbol
        }
    }
}

extension CurrencyCatalog {
    /// Currencies shown without decimals (prices are quoted in whole units).
    static func usesWholeUnits(_ symbol: String) -> Bool { symbol == "₹" || symbol == "¥" }
}
