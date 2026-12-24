import Foundation

/// A single paintable wall measured as width × height in the project's length unit.
struct Wall: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: String
    var name: String
    var width: Double
    var height: Double

    init(id: String = UUID().uuidString, name: String = "", width: Double, height: Double) {
        self.id = id
        self.name = name
        self.width = width
        self.height = height
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 0
        height = try c.decodeIfPresent(Double.self, forKey: .height) ?? 0
    }
}
