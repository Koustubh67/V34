import Foundation

enum FinishType: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case matte = "Matte"
    case eggshell = "Eggshell"
    case satin = "Satin"
    case semiGloss = "Semi-Gloss"

    var id: String { rawValue }
    var displayName: String { rawValue }
}

/// The color chosen for a room, usually picked in the photo visualizer.
/// Photos are stored on-device only; these paths are file names relative
/// to the app's Documents/Visualizations folder.
struct WallVisualization: Codable, Equatable, Hashable, Sendable {
    var selectedHex: String
    var shadeName: String
    var finishType: FinishType
    var localBeforeImagePath: String?
    var localAfterImagePath: String?
    /// Average color of the existing wall sampled from the photo, used by the coat advisor.
    var originalWallHex: String?

    init(
        selectedHex: String,
        shadeName: String,
        finishType: FinishType,
        localBeforeImagePath: String? = nil,
        localAfterImagePath: String? = nil,
        originalWallHex: String? = nil
    ) {
        self.selectedHex = selectedHex
        self.shadeName = shadeName
        self.finishType = finishType
        self.localBeforeImagePath = localBeforeImagePath
        self.localAfterImagePath = localAfterImagePath
        self.originalWallHex = originalWallHex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        selectedHex = try c.decodeIfPresent(String.self, forKey: .selectedHex) ?? "#FFFFFF"
        shadeName = try c.decodeIfPresent(String.self, forKey: .shadeName) ?? ""
        finishType = (try? c.decodeIfPresent(FinishType.self, forKey: .finishType)) ?? .matte
        localBeforeImagePath = try c.decodeIfPresent(String.self, forKey: .localBeforeImagePath)
        localAfterImagePath = try c.decodeIfPresent(String.self, forKey: .localAfterImagePath)
        originalWallHex = try c.decodeIfPresent(String.self, forKey: .originalWallHex)
    }
}

/// A named swatch in a curated palette.
struct PaletteColor: Identifiable, Hashable, Sendable {
    var name: String
    var hex: String
    var id: String { hex + name }
}

struct ColorPalette: Identifiable, Hashable, Sendable {
    var name: String
    var colors: [PaletteColor]
    var id: String { name }
}
