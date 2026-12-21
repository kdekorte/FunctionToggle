import Foundation

@main
struct AppPreferencesTest {
    static func main() throws {
        let suite = "FunctionToggle.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let editor = AppIdentity(bundleIdentifier: "test.editor", name: "Editor")
        let player = AppIdentity(bundleIdentifier: "test.player", name: "Player")
        let browser = AppIdentity(bundleIdentifier: "test.browser", name: "Browser")
        var preferences = AppPreferences(defaults: defaults)

        precondition(preferences.effectiveMode(for: nil, defaultMode: true))
        precondition(!preferences.effectiveMode(for: editor.bundleIdentifier, defaultMode: false))
        precondition(preferences.overrides.isEmpty)
        precondition(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)

        let fileManager = FileManager.default
        let appURL = fileManager.temporaryDirectory.appendingPathComponent("FunctionToggle Wine Test \(UUID().uuidString).app")
        let executableURL = appURL.appendingPathComponent("Contents/SharedSupport/wine/bin/wine")
        try fileManager.createDirectory(at: executableURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let info: [String: String] = [
            "CFBundleIdentifier": "test.wine-host",
            "CFBundleName": "Battle.Net Test"
        ]
        (info as NSDictionary).write(to: appURL.appendingPathComponent("Contents/Info.plist"), atomically: true)
        defer { try? fileManager.removeItem(at: appURL) }

        let wineIdentity = AppIdentityResolver.resolve(
            bundleIdentifier: nil,
            name: "wine",
            bundleURL: nil,
            executableURL: executableURL
        )
        precondition(wineIdentity?.bundleIdentifier == "test.wine-host")
        precondition(wineIdentity?.name == "Battle.Net Test")
        let unnamedIdentity = AppIdentityResolver.resolve(
            bundleIdentifier: "test.unnamed",
            name: "  ",
            bundleURL: nil,
            executableURL: nil
        )
        precondition(unnamedIdentity?.name == "test.unnamed")
        precondition(AppIdentityResolver.isSikarugirApp(bundleIdentifier: "com.sikarugir.BattleNet427069637"))
        precondition(AppIdentityResolver.isSikarugirApp(bundleIdentifier: "com.sikarugir.any-created-app"))
        precondition(!AppIdentityResolver.isSikarugirApp(bundleIdentifier: "com.sikarugir"))
        precondition(!AppIdentityResolver.isSikarugirApp(bundleIdentifier: "com.apple.MediaRemoteUIService"))

        // Explicit preferences stay in place even if they initially match the default.
        try preferences.setMode(true, for: editor)
        try preferences.setMode(false, for: player)
        preferences = AppPreferences(defaults: defaults)

        precondition(preferences.overrides.count == 2)
        precondition(preferences.overrides[editor.bundleIdentifier]?.name == editor.name)
        precondition(preferences.effectiveMode(for: editor.bundleIdentifier, defaultMode: false))
        precondition(!preferences.effectiveMode(for: player.bundleIdentifier, defaultMode: true))
        precondition(preferences.effectiveMode(for: browser.bundleIdentifier, defaultMode: true))
        precondition(!preferences.effectiveMode(for: browser.bundleIdentifier, defaultMode: false))

        try preferences.setMode(false, for: editor)
        precondition(!preferences.effectiveMode(for: editor.bundleIdentifier, defaultMode: true))
        try preferences.setMode(nil, for: editor)
        preferences = AppPreferences(defaults: defaults)
        precondition(preferences.overrides.count == 1)
        precondition(preferences.effectiveMode(for: editor.bundleIdentifier, defaultMode: true))
        precondition(!preferences.effectiveMode(for: player.bundleIdentifier, defaultMode: true))

        try preferences.setMode(nil, for: player)
        precondition(AppPreferences(defaults: defaults).overrides.isEmpty)
        precondition(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
        print("App preference tests passed")
    }
}