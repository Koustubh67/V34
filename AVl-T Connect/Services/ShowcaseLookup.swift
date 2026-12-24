import Foundation
import FirebaseDatabase
import FirebaseRemoteConfig
import os

/// Finds out, at launch, whether to show the company page and which page.
@MainActor
protocol ShowcaseLookup: AnyObject {
    /// The page to show, or nil when it's off, not set up, or couldn't be read.
    /// May take a while; `LaunchGateModel` stops waiting after its own time limit.
    func currentLink() async -> ShowcaseLink?
}

/// Remote Config says whether, Realtime Database says where.
///
/// Firebase console setup:
/// 1. **Remote Config**: the parameter `showcase`, type Boolean, default value `false`. Give each
///    Country/Region condition `true` to show the page there or `false` to hide it, and publish.
/// 2. **Realtime Database**: `showcase/link` = `"https://…"` (and optionally
///    `showcase/live` = `false` to hide the page everywhere). The rules in
///    `firebase/database.rules.json` let the app read `/showcase` without signing in.
///
/// Every launch asks for the latest values, so switching on or off (and changing the link)
/// applies the next time the app is opened.
@MainActor
final class FirebaseShowcaseLookup: ShowcaseLookup {
    /// Remote Config parameter (Boolean): true shows the page, false hides it. False unless the
    /// console says otherwise.
    static let switchKey = "showcase"
    /// Realtime Database node holding the page's address.
    static let recordPath = "showcase"

    private let remoteConfig: RemoteConfig
    private let database: Database
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "AVlTConnect", category: "Showcase")

    /// Call after `FirebaseApp.configure()`.
    init(remoteConfig: RemoteConfig = .remoteConfig(), database: Database = .database()) {
        self.remoteConfig = remoteConfig
        self.database = database

        let settings = RemoteConfigSettings()
        // Every launch asks the console (one request per launch), so the switch is never stale.
        // Offline or throttled, the values the last successful fetch activated apply.
        settings.minimumFetchInterval = 0
        settings.fetchTimeout = 10
        remoteConfig.configSettings = settings
        // Never on by accident: a first launch that can't reach Remote Config stays off.
        remoteConfig.setDefaults([Self.switchKey: NSNumber(value: false)])
    }

    func currentLink() async -> ShowcaseLink? {
        // Both at once, so the answer is usually in before the splash's minimum time is up.
        async let switchedOn = isSwitchedOn()
        async let record = readRecord()
        let (isOn, found) = await (switchedOn, record)
        guard isOn else { return nil }
        guard let page = found?.page else {
            log.notice("\(Self.switchKey, privacy: .public) is true, but /\(Self.recordPath, privacy: .public) has no usable https link with live ≠ false")
            return nil
        }
        return page
    }

    /// Fetches and activates the latest values. Offline, slow or throttled: the values an
    /// earlier launch activated still apply (on a first launch, the default: off).
    private func isSwitchedOn() async -> Bool {
        do {
            _ = try await remoteConfig.fetchAndActivate()
        } catch {
            log.error("Remote Config fetch failed, using the last values: \(error.localizedDescription, privacy: .public)")
        }
        let value = remoteConfig.configValue(forKey: Self.switchKey)
        let source = value.source == .remote ? "from the console" : "app default, not found in the console"
        log.info("Remote Config \(Self.switchKey, privacy: .public) = \(value.boolValue) (\(source, privacy: .public))")
        return value.boolValue
    }

    /// The latest `/showcase` from the server, or the copy cached on the device when offline.
    private func readRecord() async -> ShowcaseRecord? {
        do {
            let snapshot = try await database.reference(withPath: Self.recordPath).getData()
            return ShowcaseRecord(databaseValue: snapshot.value)
        } catch {
            // Firebase says "client offline" for every failure; the real reason (for example
            // "permission_denied" when the rules aren't deployed) is the failure reason.
            let reason = (error as NSError).localizedFailureReason ?? error.localizedDescription
            log.error("Couldn't read /\(Self.recordPath, privacy: .public): \(reason, privacy: .public). Deployed firebase/database.rules.json?")
            return nil
        }
    }
}

/// Always gives the same answer. For tests, and for `-showcaseLink` in Debug builds.
@MainActor
final class FixedShowcaseLookup: ShowcaseLookup {
    private let link: ShowcaseLink?

    init(_ link: ShowcaseLink?) {
        self.link = link
    }

    func currentLink() async -> ShowcaseLink? { link }
}
