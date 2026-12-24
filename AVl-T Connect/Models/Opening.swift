import Foundation

enum OpeningType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case door
    case window
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .door: return "Door"
        case .window: return "Window"
        case .custom: return "Other Opening"
        }
    }
}

/// A door, window or other unpainted region deducted from the wall area.
struct Opening: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: String
    var type: OpeningType
    var label: String
    var width: Double
    var height: Double
    var count: Int
    /// Optional wall this opening sits on. `nil` means room-level deduction.
    var wallID: String?

    init(
        id: String = UUID().uuidString,
        type: OpeningType,
        label: String = "",
        width: Double,
        height: Double,
        count: Int = 1,
        wallID: String? = nil
    ) {
        self.id = id
        self.type = type
        self.label = label
        self.width = width
        self.height = height
        self.count = count
        self.wallID = wallID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        type = (try? c.decodeIfPresent(OpeningType.self, forKey: .type)) ?? .custom
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 0
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 0
        count = try c.decodeIfPresent(Int.self, forKey: .count) ?? 1
        wallID = try c.decodeIfPresent(String.self, forKey: .wallID)
    }
}
