import AppKit
import Foundation

private enum KeyboardFunctionKeyPreference {
    static let domain = "-g"
    static let key = "com.apple.keyboard.fnState"

    static func read() -> Bool? {
        guard let output = runDefaults(arguments: ["read", domain, key]),
              let value = String(data: output, encoding: .utf8) else {
            return nil
        }

        return ["1", "true", "yes"].contains(value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    static func write(_ enabled: Bool) -> Bool {
        runDefaults(arguments: ["write", domain, key, "-bool", enabled ? "YES" : "NO"]) != nil
    }

    private static func runDefaults(arguments: [String]) -> Data? {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = output

        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return process.terminationStatus == 0 ? data : nil
        } catch {
            return nil
        }
    }
}

@main
final class FunctionToggleAppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var stateRefreshTimer: Timer?
    private var workspaceObserver: NSObjectProtocol?
    private var activeApp: AppIdentity?
    private var appPreferences = AppPreferences()
    private var defaultMode = false
    private lazy var functionKeycap = keycapImage(label: "Fn")
    private lazy var specialKeycap = keycapImage(symbolName: "globe")
    private lazy var unknownKeycap = keycapImage(label: "?")

    static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--check-live-mode"]) {
            do {
                print("Saved fnState: \((KeyboardFunctionKeyPreference.read() ?? false) ? 1 : 0)")
                print("Live HIDFKeyMode: \(try LiveFunctionKeyMode.read() ? 1 : 0)")
            } catch {
                fputs("\(error.localizedDescription)\n", stderr)
                exit(1)
            }
            return
        }
        let application = NSApplication.shared
        let delegate = FunctionToggleAppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        defaultMode = KeyboardFunctionKeyPreference.read() ?? (try? LiveFunctionKeyMode.read()) ?? false
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.applyActiveAppMode()
        }
        applyActiveAppMode()
        stateRefreshTimer = Timer.scheduledTimer(
            timeInterval: 1,
            target: self,
            selector: #selector(refreshMenuState),
            userInfo: nil,
            repeats: true
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        stateRefreshTimer?.invalidate()
        if let workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(workspaceObserver)
        }
        if effectiveMode != defaultMode {
            do {
                try applyMode(defaultMode)
            } catch {
                NSLog("Could not restore the default function-key mode: %@", error.localizedDescription)
            }
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard statusItem.menu == nil else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            updateActiveApp()
            let menu = makeStatusMenu()
            menu.delegate = self
            // Route through the status item so AppKit handles placement and appearance.
            statusItem.menu = menu
            sender.performClick(nil)
        } else {
            toggleFunctionKeys()
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        // Detach after menu tracking so the next left-click invokes the quick toggle.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.statusItem.menu === menu else { return }
            self.statusItem.menu = nil
        }
    }

    private func appIdentity(for application: NSRunningApplication) -> AppIdentity? {
        guard application.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return nil }
        return AppIdentityResolver.resolve(
            bundleIdentifier: application.bundleIdentifier,
            name: application.localizedName,
            bundleURL: application.bundleURL,
            executableURL: application.executableURL
        )
    }

    private func updateActiveApp() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        // Opening a status menu or alert must not replace the app the user was working in.
        if frontmost?.processIdentifier == ProcessInfo.processInfo.processIdentifier { return }
        activeApp = frontmost.flatMap(appIdentity(for:))
    }

    private var effectiveMode: Bool {
        appPreferences.effectiveMode(for: activeApp?.bundleIdentifier, defaultMode: defaultMode)
    }

    private func applyMode(_ mode: Bool) throws {
        if try LiveFunctionKeyMode.read() != mode {
            try LiveFunctionKeyMode.write(mode)
        }
    }

    private func applyActiveAppMode() {
        updateActiveApp()
        do {
            try applyMode(effectiveMode)
        } catch {
            NSLog("Could not switch the function-key mode: %@", error.localizedDescription)
        }
        refreshMenuState()
    }

    private struct ModeChoice {
        let app: AppIdentity?
        let mode: Bool?
    }

    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        let currentMode = (try? LiveFunctionKeyMode.read()).map(modeTitle) ?? "Unknown"
        menu.addItem(NSMenuItem(title: "Current Mode: \(currentMode)", action: nil, keyEquivalent: ""))
        menu.addItem(.separator())
        addSubmenu(modeMenu(for: nil), titled: "Default Mode", to: menu)
        if let activeApp {
            addSubmenu(modeMenu(for: activeApp), titled: "Active App: \(activeApp.name)", to: menu)
        }
        let runningApps = otherRunningApps()
        if !runningApps.isEmpty {
            addSubmenu(appMenu(for: runningApps), titled: "Other Running Apps", to: menu)
        }
        addSubmenu(appMenu(for: savedApps()), titled: "Saved App Preferences", to: menu)
        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "Quit FunctionToggle", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    private func modeMenu(for app: AppIdentity?) -> NSMenu {
        let menu = NSMenu()
        let selectedMode: Bool?
        if let app {
            selectedMode = appPreferences.overrides[app.bundleIdentifier]?.standardFunctionKeys
        } else {
            selectedMode = defaultMode
        }
        for mode in [true, false] {
            let item = modeItem(modeTitle(mode), choice: ModeChoice(app: app, mode: mode))
            item.state = selectedMode == mode ? .on : .off
            menu.addItem(item)
        }
        if let app {
            menu.addItem(.separator())
            let title = selectedMode == nil ? "Using Default Mode" : "Forget Preference"
            let item = modeItem(title, choice: ModeChoice(app: app, mode: nil))
            item.state = selectedMode == nil ? .on : .off
            if selectedMode == nil { item.action = nil }
            menu.addItem(item)
        }
        return menu
    }

    private func appMenu(for apps: [AppIdentity]) -> NSMenu {
        let menu = NSMenu()
        if apps.isEmpty {
            menu.addItem(NSMenuItem(title: "No Saved Preferences", action: nil, keyEquivalent: ""))
        }
        for app in apps {
            addSubmenu(modeMenu(for: app), titled: app.name, to: menu)
        }
        return menu
    }

    private func addSubmenu(_ submenu: NSMenu, titled title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = submenu
        menu.addItem(item)
    }

    private func modeItem(_ title: String, choice: ModeChoice) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(selectMode(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = choice
        return item
    }

    private func otherRunningApps() -> [AppIdentity] {
        var seen = Set<String>()
        if let activeApp { seen.insert(activeApp.bundleIdentifier) }
        return NSWorkspace.shared.runningApplications
            // Keep the foreground-app list, except Sikarugir hosts are deliberately
            // background-only even while their Wine window is visible.
            .filter {
                $0.activationPolicy == .regular ||
                AppIdentityResolver.isSikarugirApp(bundleIdentifier: $0.bundleIdentifier)
            }
            .compactMap(appIdentity(for:))
            .filter { seen.insert($0.bundleIdentifier).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func savedApps() -> [AppIdentity] {
        appPreferences.overrides.map { AppIdentity(bundleIdentifier: $0.key, name: $0.value.name) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func modeTitle(_ mode: Bool) -> String {
        mode ? "Standard F1–F12 Keys" : "Special / Media Keys"
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let choice = sender.representedObject as? ModeChoice else { return }
        changeMode {
            if let app = choice.app {
                try appPreferences.setMode(choice.mode, for: app)
                if app.bundleIdentifier == activeApp?.bundleIdentifier {
                    try applyMode(effectiveMode)
                }
            } else if let mode = choice.mode {
                try setDefaultMode(mode)
            }
        }
    }

    private func toggleFunctionKeys() {
        changeMode {
            let mode = try !LiveFunctionKeyMode.read()
            if let activeApp, appPreferences.overrides[activeApp.bundleIdentifier] != nil {
                try appPreferences.setMode(mode, for: activeApp)
                try applyMode(mode)
            } else {
                try setDefaultMode(mode)
            }
        }
    }

    private func setDefaultMode(_ mode: Bool) throws {
        guard KeyboardFunctionKeyPreference.write(mode) else {
            throw LiveFunctionKeyMode.Failure("The default function-key mode could not be saved.")
        }
        defaultMode = mode
        try applyMode(effectiveMode)
        DistributedNotificationCenter.default().postNotificationName(
            Notification.Name("com.apple.keyboard.fnstatedidchange"), object: nil,
            userInfo: nil, deliverImmediately: true
        )
    }

    private func changeMode(_ action: () throws -> Void) {
        updateActiveApp()
        do {
            try action()
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change the keyboard setting"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }

        refreshMenuState()
    }

    @objc private func refreshMenuState() {
        guard let standardFunctionKeys = try? LiveFunctionKeyMode.read() else {
            updateStatusButton(image: unknownKeycap, description: "Could not read live function-key mode")
            return
        }
        let scope = activeApp.flatMap { appPreferences.overrides[$0.bundleIdentifier]?.name } ?? "default mode"
        let description = "\(modeTitle(standardFunctionKeys)) — click to toggle \(scope)"
        updateStatusButton(image: standardFunctionKeys ? functionKeycap : specialKeycap, description: description)
    }

    private func updateStatusButton(image: NSImage, description: String) {
        guard let button = statusItem?.button else { return }
        if button.image !== image { button.image = image }
        guard button.toolTip != description else { return }
        button.toolTip = description
        button.setAccessibilityLabel(description)
    }

    private func keycapImage(label: String? = nil, symbolName: String? = nil) -> NSImage {
        let size = NSSize(width: 25, height: 18)
        let image = NSImage(size: size)
        image.lockFocus()

        let keycap = NSBezierPath(roundedRect: NSRect(x: 0.75, y: 0.75, width: 23.5, height: 16.5), xRadius: 4, yRadius: 4)
        NSColor.black.setStroke()
        keycap.lineWidth = 1.25
        keycap.stroke()

        if let label {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: NSColor.black
            ]
            let textSize = (label as NSString).size(withAttributes: attributes)
            (label as NSString).draw(
                at: NSPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2 - 0.5),
                withAttributes: attributes
            )
        } else if let symbolName,
                  let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
            let configuredSymbol = symbol.withSymbolConfiguration(configuration) ?? symbol
            configuredSymbol.draw(in: NSRect(x: 7, y: 4, width: 11, height: 11))
        }

        image.unlockFocus()
        image.isTemplate = true
        return image
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}