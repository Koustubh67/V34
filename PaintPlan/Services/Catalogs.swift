import Foundation

/// Curated wall-color palettes bundled with the app.
enum ColorPaletteCatalog {
    static let palettes: [ColorPalette] = [
        ColorPalette(name: "Soft Neutrals", colors: [
            PaletteColor(name: "Chalk White", hex: "#F4F1EA"),
            PaletteColor(name: "Linen", hex: "#EDE4D3"),
            PaletteColor(name: "Warm Greige", hex: "#CFC5B4"),
            PaletteColor(name: "Mushroom", hex: "#B3A594"),
            PaletteColor(name: "Pebble Grey", hex: "#A9A9A3"),
            PaletteColor(name: "Charcoal", hex: "#4A4A48"),
        ]),
        ColorPalette(name: "Greens", colors: [
            PaletteColor(name: "Sage Green", hex: "#A3B18A"),
            PaletteColor(name: "Eucalyptus", hex: "#8FA89B"),
            PaletteColor(name: "Olive Grove", hex: "#7A7D4E"),
            PaletteColor(name: "Mint Whisper", hex: "#D5E8D4"),
            PaletteColor(name: "Forest", hex: "#2F4A3A"),
            PaletteColor(name: "Pistachio", hex: "#C5D6A8"),
        ]),
        ColorPalette(name: "Blues", colors: [
            PaletteColor(name: "Powder Blue", hex: "#C9DCE8"),
            PaletteColor(name: "Coastal Blue", hex: "#7FA3BE"),
            PaletteColor(name: "Denim", hex: "#4F6D8F"),
            PaletteColor(name: "Navy Night", hex: "#24344D"),
            PaletteColor(name: "Teal Lagoon", hex: "#3E7C80"),
            PaletteColor(name: "Sky Mist", hex: "#E3EEF3"),
        ]),
        ColorPalette(name: "Warm Tones", colors: [
            PaletteColor(name: "Terracotta", hex: "#C2693E"),
            PaletteColor(name: "Peach Blush", hex: "#F2C6A8"),
            PaletteColor(name: "Mustard", hex: "#D4A22B"),
            PaletteColor(name: "Butter Cream", hex: "#F6E7B8"),
            PaletteColor(name: "Dusty Rose", hex: "#D3A1A0"),
            PaletteColor(name: "Clay", hex: "#A86A52"),
        ]),
        ColorPalette(name: "Bold Accents", colors: [
            PaletteColor(name: "Emerald", hex: "#1F6E54"),
            PaletteColor(name: "Plum", hex: "#5E3A57"),
            PaletteColor(name: "Burgundy", hex: "#6E2632"),
            PaletteColor(name: "Ochre", hex: "#B57A1F"),
            PaletteColor(name: "Indigo", hex: "#33406E"),
            PaletteColor(name: "Graphite", hex: "#2E3033"),
        ]),
    ]

    /// Popular picks shown for one-tap selection before opening the full catalog.
    static let featured: [PaletteColor] = {
        let names = ["Chalk White", "Warm Greige", "Sage Green", "Powder Blue", "Coastal Blue",
                     "Peach Blush", "Terracotta", "Dusty Rose", "Navy Night", "Emerald"]
        let all = palettes.flatMap(\.colors)
        return names.compactMap { name in all.first { $0.name == name } }
    }()
}

/// Common room names offered when creating projects and rooms.
enum RoomCatalog {
    static let commonNames = [
        "Living Room", "Master Bedroom", "Bedroom", "Kids Room", "Kitchen",
        "Dining Room", "Study", "Bathroom", "Hallway", "Balcony",
    ]
}

/// Fallback market-average presets used until (or if) `appConfig/pricingPresets`
/// is available in the Realtime Database. Prices are ballpark per-liter figures.
enum PricingPresetCatalog {
    static let bundled: [PricingPreset] = {
        let tiers: [(String, String, Double)] = [
            ("Standard Matte", "Matte", 11),
            ("Washable Satin", "Satin", 10),
            ("Luxury Silk", "Eggshell", 10.5),
            ("Primer", "Primer", 9.5),
        ]
        let prices: [String: [Double]] = [
            "₹": [260, 380, 560, 190],
            "$": [9.5, 12.5, 17, 7.5],
            "€": [9, 12, 16, 7],
            "£": [8, 11, 15, 6],
            "A$": [14, 19, 26, 11],
            "C$": [13, 17, 23, 10],
            "AED": [28, 40, 58, 22],
            "R": [150, 210, 300, 120],
            "¥": [1400, 1900, 2600, 1100],
        ]
        return prices.keys.sorted().flatMap { symbol in
            zip(tiers, prices[symbol] ?? []).map { tier, price in
                PricingPreset(
                    tierName: tier.0, finish: tier.1, avgPricePerLiter: price,
                    defaultCoverage: tier.2, currencySymbol: symbol
                )
            }
        }
    }()
}
