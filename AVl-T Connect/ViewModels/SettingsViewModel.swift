import Foundation
import Observation

@MainActor
@Observable
final class SettingsViewModel {
    private let store: ProjectStore

    var currency: String {
        didSet { if oldValue != currency { save() } }
    }

    var unit: UnitSystem {
        didSet { if oldValue != unit { save() } }
    }

    /// Name on the profile card; empty shows "Guest".
    var userName: String {
        didSet { AppPreferences.userName = userName }
    }

    let currencyOptions = CurrencyCatalog.supportedSymbols

    init(store: ProjectStore) {
        self.store = store
        self.currency = AppPreferences.currencySymbol
        self.unit = AppPreferences.unitSystem
        self.userName = AppPreferences.userName
    }

    var displayName: String { userName.isEmpty ? "Guest" : userName }
    var isGuest: Bool { userName.isEmpty }

    var initials: String {
        let letters = userName.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return letters.uppercased()
    }

    var projectCount: Int { store.projects.count }

    func setName(_ name: String) {
        userName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Wipes everything on this device: projects, photos, profile name, saved colors and defaults.
    func resetEverything() {
        store.deleteAllProjects()
        AppPreferences.resetAll()
        userName = ""
        currency = AppPreferences.currencySymbol
        unit = AppPreferences.unitSystem
    }

    var deviceID: String {
        guard let uid = store.uid else { return "Setting up…" }
        return String(uid.prefix(10)) + "…"
    }

    var syncStatus: String {
        if store.syncError != nil { return "Sync blocked" }
        switch store.syncState {
        case .idle, .connecting: return "Connecting…"
        case .waitingForNetwork: return "Offline – saved on device"
        case .ready: return "Saved automatically"
        }
    }

    var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func save() {
        store.updatePreferences(unit: unit, currencySymbol: currency)
    }
}
