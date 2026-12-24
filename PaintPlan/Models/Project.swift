import Foundation

/// A master painting project (e.g. "3BHK Apartment Repaint") containing rooms.
struct Project: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: String
    var name: String
    var currencySymbol: String
    var unitSystem: UnitSystem
    var createdAt: Date
    var updatedAt: Date
    /// Rooms are stored in a child node and attached by the repository,
    /// so they are not part of the project's own coding keys.
    var rooms: [Room] = []

    enum CodingKeys: String, CodingKey {
        case id, name, currencySymbol, unitSystem, createdAt, updatedAt
    }

    init(
        id: String = UUID().uuidString,
        name: String,
        currencySymbol: String,
        unitSystem: UnitSystem,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        rooms: [Room] = []
    ) {
        self.id = id
        self.name = name
        self.currencySymbol = currencySymbol
        self.unitSystem = unitSystem
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.rooms = rooms
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Untitled Project"
        currencySymbol = try c.decodeIfPresent(String.self, forKey: .currencySymbol) ?? "$"
        unitSystem = (try? c.decodeIfPresent(UnitSystem.self, forKey: .unitSystem)) ?? .feet
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
        rooms = []
    }
}
