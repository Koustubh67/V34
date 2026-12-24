import Foundation

protocol ColorAdvising: AnyObject {
    func suggestions(for request: AdvisorRequest) async throws -> AdvisorResult
}

enum AdvisorError: Error {
    case notConfigured
    case server(Int)
    case empty
}

/// Where the advisor Worker lives. The Worker holds the AI key; the app never sees it.
/// After `wrangler deploy`, put the printed URL here.
enum AdvisorConfig {
    static let endpoint = URL(string: "https://avl-t-connect-advisor.REPLACE-WITH-YOUR-SUBDOMAIN.workers.dev/suggest")

    static var isConfigured: Bool {
        guard let host = endpoint?.host else { return false }
        return !host.contains("REPLACE")
    }
}

// MARK: - Online (Cloudflare Worker)

/// Calls the Worker with the user's Firebase ID token. The request carries only the form answers.
final class RemoteColorAdvisor: ColorAdvising {
    private let auth: AuthServicing
    private let endpoint: URL?
    private let session: URLSession

    init(auth: AuthServicing, endpoint: URL? = AdvisorConfig.endpoint, session: URLSession = .shared) {
        self.auth = auth
        self.endpoint = AdvisorConfig.isConfigured || endpoint != AdvisorConfig.endpoint ? endpoint : nil
        self.session = session
    }

    private struct Wire: Encodable {
        let room: String
        let light: String
        let moods: [String]
        let currentHex: String?
        let notes: String
    }

    private struct Reply: Decodable {
        let suggestions: [ColorSuggestion]
    }

    func suggestions(for request: AdvisorRequest) async throws -> AdvisorResult {
        guard let endpoint else { throw AdvisorError.notConfigured }
        let token = try await auth.idToken()

        var urlRequest = URLRequest(url: endpoint, timeoutInterval: 25)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        urlRequest.httpBody = try JSONEncoder().encode(Wire(
            room: request.room,
            light: request.light.rawValue,
            moods: request.moods.map(\.rawValue),
            currentHex: request.currentHex.flatMap(ColorMath.normalizedHex),
            notes: String(request.notes.prefix(AdvisorRequest.maxNotesLength))
        ))

        let (data, response) = try await session.data(for: urlRequest)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw AdvisorError.server(status) }

        let cleaned = try JSONDecoder().decode(Reply.self, from: data).suggestions.compactMap { item -> ColorSuggestion? in
            guard let hex = ColorMath.normalizedHex(item.hex) else { return nil }
            return ColorSuggestion(name: item.name, hex: hex, reason: item.reason)
        }
        guard !cleaned.isEmpty else { throw AdvisorError.empty }
        return AdvisorResult(suggestions: Array(cleaned.prefix(4)), isOffline: false)
    }
}

// MARK: - Offline

/// Built-in ideas from the bundled palettes, ranked by the chosen mood, light and room.
/// Works with no network, so the feature never dead-ends.
final class LocalColorAdvisor: ColorAdvising {
    private static let moodColors: [WallMood: Set<String>] = [
        .calm: ["Powder Blue", "Sage Green", "Eucalyptus", "Mint Whisper", "Sky Mist", "Chalk White"],
        .cozy: ["Warm Greige", "Linen", "Clay", "Butter Cream", "Mushroom", "Terracotta", "Peach Blush"],
        .fresh: ["Mint Whisper", "Pistachio", "Powder Blue", "Chalk White", "Sky Mist", "Eucalyptus"],
        .bold: ["Emerald", "Plum", "Burgundy", "Navy Night", "Ochre", "Indigo", "Terracotta"],
        .elegant: ["Charcoal", "Warm Greige", "Navy Night", "Dusty Rose", "Graphite", "Pebble Grey", "Plum"],
        .playful: ["Mustard", "Peach Blush", "Coastal Blue", "Dusty Rose", "Teal Lagoon", "Pistachio"],
    ]

    func suggestions(for request: AdvisorRequest) async throws -> AdvisorResult {
        AdvisorResult(suggestions: rank(request), isOffline: true)
    }

    func rank(_ request: AdvisorRequest) -> [ColorSuggestion] {
        let all = ColorPaletteCatalog.palettes.flatMap(\.colors)
        let wantsLight = request.light == .dim || ["kitchen"].contains(request.room)

        let scored: [(PaletteColor, Double)] = all.map { color in
            var score = 0.0
            for mood in request.moods where Self.moodColors[mood]?.contains(color.name) == true { score += 3 }
            if request.moods.isEmpty { score += 1 }
            let luminance = ColorMath.rgb(fromHex: color.hex).map(ColorMath.relativeLuminance) ?? 0.5
            if wantsLight { score += (luminance - 0.3) * 4 }
            if request.light == .bright, request.moods.contains(.bold) { score += (0.4 - luminance) * 2 }
            if request.currentHex.flatMap(ColorMath.normalizedHex) == color.hex { score -= 5 }
            return (color, score)
        }

        return scored
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name < $1.0.name }
            .prefix(4)
            .map { ColorSuggestion(name: $0.0.name, hex: $0.0.hex, reason: reason(for: $0.0, request)) }
    }

    private func reason(for color: PaletteColor, _ request: AdvisorRequest) -> String {
        let room = request.room == "hall" ? "living space" : request.room
        let matched = request.moods.first { Self.moodColors[$0]?.contains(color.name) == true }
        var parts: [String] = []
        if let matched {
            let article = "aeiou".contains(matched.rawValue.first ?? "x") ? "an" : "a"
            parts.append("Gives your \(room) \(article) \(matched.rawValue) feel.")
        }
        switch request.light {
        case .dim: parts.append("A lighter tone that opens up a room with little daylight.")
        case .bright: parts.append("Holds its depth in strong daylight.")
        case .average: parts.append("Balanced for everyday light.")
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - Combined

/// Tries the online advisor first and quietly falls back to the built-in ideas.
final class FallbackColorAdvisor: ColorAdvising {
    private let primary: ColorAdvising
    private let fallback: ColorAdvising

    init(primary: ColorAdvising, fallback: ColorAdvising) {
        self.primary = primary
        self.fallback = fallback
    }

    func suggestions(for request: AdvisorRequest) async throws -> AdvisorResult {
        do {
            return try await primary.suggestions(for: request)
        } catch {
            return try await fallback.suggestions(for: request)
        }
    }
}
