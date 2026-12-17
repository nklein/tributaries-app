import Foundation

/// The choices on the settings screen, kept in `UserDefaults`.
public struct AppSettings: Equatable, Sendable, Codable {
    /// Which control plane to register with.
    public enum Registry: Equatable, Sendable, Codable {
        /// None chosen yet.
        case none
        /// One found on the local network, by its DNS-SD service name.
        case discovered(name: String)
        /// A typed-in `host:port`.
        case typed(endpoint: String)
    }

    public var registry: Registry = .none
    /// The host the control plane and other components reach this device at. Empty
    /// means this device's LAN address, worked out when the host starts.
    public var advertiseHost = ""
    public var overlayMode: OverlayMode = .interactive

    public init(registry: Registry = .none, advertiseHost: String = "", overlayMode: OverlayMode = .interactive) {
        self.registry = registry
        self.advertiseHost = advertiseHost
        self.overlayMode = overlayMode
    }

    static let key = "tributaries.settings"

    /// The saved settings, or the defaults if none are saved or they can't be read.
    public static func load(from defaults: UserDefaults = .standard) -> AppSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data)
        else { return AppSettings() }
        return settings
    }

    public func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// Checks a typed-in `host:port`, such as `192.168.1.20:5700` or `[fe80::1]:5700`.
/// Returns it trimmed, or nil if it isn't one.
public func validEndpoint(_ text: String) -> String? {
    let text = text.trimmingCharacters(in: .whitespaces)
    guard let colon = text.lastIndex(of: ":"),
          let port = Int(text[text.index(after: colon)...]), (1...65535).contains(port)
    else { return nil }
    let host = text[..<colon]
    guard !host.isEmpty, !host.contains(" ") else { return nil }
    if host.contains(":") {
        // An IPv6 address must be in brackets, or the port is ambiguous.
        guard host.hasPrefix("["), host.hasSuffix("]") else { return nil }
    }
    return text
}
