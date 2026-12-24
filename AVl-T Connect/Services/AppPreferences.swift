import Foundation

/// Default currency and unit for new projects, stored in UserDefaults
/// (the same keys are readable through `@AppStorage`).
enum AppPreferences {
    static let currencyKey = "preferredCurrencySymbol"
    static let unitKey = "preferredUnit"
    static let userNameKey = "profileName"
    /// 0 = System, 1 = Light, 2 = Dark.
    static let appearanceKey = "appearanceMode"
    /// Dark until the user picks otherwise in Settings.
    static let defaultAppearance = 2
    /// 0 = not asked yet, 1 = online color ideas allowed, 2 = built-in ideas only.
    static let advisorConsentKey = "advisorConsent"

    /// The name shown on the profile card. Empty means "Guest".
    static var userName: String {
        get { UserDefaults.standard.string(forKey: userNameKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: userNameKey) }
    }

    /// US dollars unless the user picks another currency.
    static let defaultCurrencySymbol = "$"

    static var currencySymbol: String {
        get { UserDefaults.standard.string(forKey: currencyKey) ?? defaultCurrencySymbol }
        set { UserDefaults.standard.set(newValue, forKey: currencyKey) }
    }

    static var unitSystem: UnitSystem {
        get {
            UserDefaults.standard.string(forKey: unitKey).flatMap(UnitSystem.init(rawValue:)) ?? localeUnit
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: unitKey) }
    }

    /// Forgets the profile name, saved colors and default currency/units (back to US dollars and region units).
    /// The appearance choice is a display setting and is kept.
    static func resetAll() {
        let defaults = UserDefaults.standard
        for key in [currencyKey, unitKey, userNameKey, advisorConsentKey, "savedCustomColors"] {
            defaults.removeObject(forKey: key)
        }
    }

    /// Regions where room dimensions are usually quoted in feet; elsewhere the locale decides.
    private static var localeUnit: UnitSystem {
        switch Locale.current.region?.identifier {
        case "US", "IN": return .feet
        default: return Locale.current.measurementSystem == .us ? .feet : .meters
        }
    }
}
