import Foundation

struct AppIdentity {
    let bundleIdentifier: String
    let name: String
}

enum AppIdentityResolver {
    static func isSikarugirApp(bundleIdentifier: String?) -> Bool {
        bundleIdentifier?.hasPrefix("com.sikarugir.") == true
    }

    static func resolve(bundleIdentifier: String?, name: String?, bundleURL: URL?, executableURL: URL?) -> AppIdentity? {
        if let bundleIdentifier {
            let displayName = name?.trimmingCharacters(in: .whitespacesAndNewlines)
            return AppIdentity(bundleIdentifier: bundleIdentifier, name: displayName?.isEmpty == false ? displayName! : bundleIdentifier)
        }

        guard let appURL = enclosingAppURL(for: executableURL),
              let bundle = Bundle(url: appURL),
              let bundleIdentifier = bundle.bundleIdentifier else { return nil }
        let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? appURL.deletingPathExtension().lastPathComponent
        return AppIdentity(bundleIdentifier: bundleIdentifier, name: displayName)
    }

    private static func enclosingAppURL(for executableURL: URL?) -> URL? {
        guard var url = executableURL?.standardizedFileURL else { return nil }
        while url.path != "/" {
            if url.pathExtension == "app" { return url }
            url.deleteLastPathComponent()
        }
        return nil
    }
}

struct AppPreferences {
    struct Override: Codable {
        let name: String
        let standardFunctionKeys: Bool
    }

    private static let key = "appFunctionKeyOverrides"
    private let defaults: UserDefaults
    private(set) var overrides: [String: Override]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        overrides = defaults.data(forKey: Self.key)
            .flatMap { try? PropertyListDecoder().decode([String: Override].self, from: $0) } ?? [:]
    }

    func effectiveMode(for bundleIdentifier: String?, defaultMode: Bool) -> Bool {
        bundleIdentifier.flatMap { overrides[$0]?.standardFunctionKeys } ?? defaultMode
    }

    mutating func setMode(_ mode: Bool?, for app: AppIdentity) throws {
        var updated = overrides
        updated[app.bundleIdentifier] = mode.map { Override(name: app.name, standardFunctionKeys: $0) }
        if updated.isEmpty {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set(try PropertyListEncoder().encode(updated), forKey: Self.key)
        }
        overrides = updated
    }
}