import Foundation

/// The company web page shown between the splash and the app.
///
/// Two places configure it (see `FirebaseShowcaseLookup`):
/// - Remote Config `showcase` (Boolean) switches it on (true) or off (false). Its Country/Region
///   conditions in the Firebase console decide per country.
/// - Realtime Database `/showcase` says which page, so the address can change at any time without
///   an app update (for example while the site is down):
///
///       showcase/link   "https://…"   the page to open. https only.
///       showcase/live   true / false  optional. false hides the page at once, in every country.
///
/// Anything missing, invalid, slow or offline means the app simply opens as usual.
struct ShowcaseLink: Equatable, Sendable {
    /// The page the screen opens with, and goes back to with Home.
    let start: URL
    /// The site it belongs to, lowercased and without "www.". Its pages and subdomains stay in
    /// the screen; links to other sites open in Safari.
    let site: String

    /// nil unless `address` is an https link with a host.
    init?(address: String?) {
        guard let text = address?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              let url = URL(string: text),
              url.scheme?.lowercased() == "https",
              let host = Self.siteName(of: url) else { return nil }
        start = url
        site = host
    }

    /// `www.company.com` → `company.com`. nil when the link has no host.
    static func siteName(of url: URL) -> String? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// `url` is on `site` itself or one of its subdomains. `notcompany.com` is not on `company.com`.
    static func isOn(_ url: URL, site: String) -> Bool {
        guard let host = siteName(of: url) else { return false }
        return host == site || host.hasSuffix("." + site)
    }
}

/// `/showcase` as stored in Realtime Database.
struct ShowcaseRecord: Equatable, Sendable {
    var link: String?
    var live = true

    init(link: String?, live: Bool = true) {
        self.link = link
        self.live = live
    }

    /// A snapshot's value. nil when the node doesn't exist or isn't an object.
    init?(databaseValue: Any?) {
        guard let node = databaseValue as? [String: Any] else { return nil }
        link = node["link"] as? String
        live = Self.flag(node["live"]) ?? true
    }

    /// The page to show: nil when it's switched off here or the address isn't usable.
    var page: ShowcaseLink? {
        live ? ShowcaseLink(address: link) : nil
    }

    /// The console stores true / false, but a value typed in as text ("false") counts too.
    private static func flag(_ value: Any?) -> Bool? {
        if let value = value as? Bool { return value }
        switch (value as? String)?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }
}

/// What the company page does with a request to load something.
enum ShowcaseRoute: Equatable {
    /// Load it in the page.
    case open
    /// Give it to iOS: Safari, Mail, Phone, the App Store or another app.
    case handOff
    /// Ignore it.
    case drop
}

extension ShowcaseLink {
    /// Links that only open a draft or ask first, so the page's own script may use them
    /// (a contact form that opens an email).
    private static let contactSchemes: Set<String> = ["mailto", "tel", "sms", "facetime"]

    /// Where a request goes.
    /// - Parameters:
    ///   - mainFrame: false for a frame inside the page (an embedded video or map).
    ///   - tapped: the person tapped a link. Redirects, the page's scripts, forms, Reload and
    ///     Back / Forward are not taps.
    ///   - showingSite: the site of the page on screen now. A redirect may have moved the page to
    ///     another domain; that domain's own links then stay in the page too.
    func route(for url: URL, mainFrame: Bool, tapped: Bool, showingSite: String?) -> ShowcaseRoute {
        let scheme = url.scheme?.lowercased() ?? ""
        switch scheme {
        case "about", "blob", "data":
            return .open
        case "https":
            // Embedded content, and wherever the site itself sends the page, load in the page.
            guard mainFrame, tapped else { return .open }
            if Self.isOn(url, site: site) { return .open }
            if let showingSite, Self.isOn(url, site: showingSite) { return .open }
            return .handOff
        case "http":
            // App Transport Security blocks plain http in the page. Safari can open a tapped one.
            return mainFrame && tapped ? .handOff : .drop
        case "", "javascript", "file":
            return .drop
        default:
            guard mainFrame else { return .drop }
            if Self.contactSchemes.contains(scheme) { return .handOff }
            // Other apps (App Store, Maps, WhatsApp…) open only on a tap, never by themselves.
            return tapped ? .handOff : .drop
        }
    }
}
