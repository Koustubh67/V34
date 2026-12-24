import Foundation

enum WallLight: String, CaseIterable, Identifiable, Codable, Sendable {
    case bright, average, dim
    var id: String { rawValue }
}

enum WallMood: String, CaseIterable, Identifiable, Codable, Sendable {
    case calm, cozy, fresh, bold, elegant, playful
    var id: String { rawValue }
}

/// What the user tells the advisor. Only these answers are ever sent: never photos or project data.
struct AdvisorRequest: Equatable, Codable, Sendable {
    /// "hall", "bedroom", "kitchen", "balcony" or "dining".
    var room: String
    var light: WallLight
    var moods: [WallMood]
    var currentHex: String?
    var notes: String

    static let maxNotesLength = 200
}

struct ColorSuggestion: Identifiable, Equatable, Codable, Sendable {
    var name: String
    var hex: String
    var reason: String
    var id: String { hex + name }
}

struct AdvisorResult: Equatable, Sendable {
    var suggestions: [ColorSuggestion]
    /// True when the online advisor couldn't be reached and the built-in ideas were used.
    var isOffline: Bool
}
