import AppKit
import Foundation

private enum KeyboardFunctionKeyPreference {
    static let domain = "-g"
    static let key = "com.apple.keyboard.fnState"

    static func read() -> Bool {
        guard let output = runDefaults(arguments: ["read", domain, key]),
              let value = String(data: output, encoding: .utf8) else {
            return false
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
final class FunctionToggleAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var functionKeysMenuItem: NSMenuItem!
    private var contextMenu: NSMenu!
    private var stateRefreshTimer: Timer?
    private lazy var functionKeycap = keycapImage(label: "Fn")
    private lazy var specialKeycap = keycapImage(symbolName: "globe")
    private lazy var unknownKeycap = keycapImage(label: "?")

    static func main() {
        if CommandLine.arguments.dropFirst().elementsEqual(["--check-live-mode"]) {
            do {
                print("Saved fnState: \(KeyboardFunctionKeyPreference.read() ? 1 : 0)")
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

        contextMenu = NSMenu()
        functionKeysMenuItem = NSMenuItem(
            title: "Use F1, F2, etc. as standard function keys",
            action: #selector(toggleFunctionKeys(_:)),
            keyEquivalent: ""
        )
        functionKeysMenuItem.target = self
        contextMenu.addItem(functionKeysMenuItem)
        contextMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit FunctionToggle", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        contextMenu.addItem(quitItem)

        refreshMenuState()
        stateRefreshTimer = Timer.scheduledTimer(
            timeInterval: 1,
            target: self,
            selector: #selector(refreshMenuState),
            userInfo: nil,
            repeats: true
        )
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            refreshMenuState()
            contextMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
        } else {
            toggleFunctionKeys(functionKeysMenuItem)
        }
    }

    @objc private func toggleFunctionKeys(_ sender: NSMenuItem) {
        do {
            let enabled = try !LiveFunctionKeyMode.read()
            try LiveFunctionKeyMode.write(enabled)
            guard KeyboardFunctionKeyPreference.write(enabled) else {
                throw LiveFunctionKeyMode.Failure("The live mode changed, but the preference could not be saved.")
            }
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name("com.apple.keyboard.fnstatedidchange"), object: nil,
                userInfo: nil, deliverImmediately: true
            )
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
            functionKeysMenuItem?.state = .mixed
            updateStatusButton(image: unknownKeycap, description: "Could not read live function-key mode")
            return
        }
        functionKeysMenuItem?.state = standardFunctionKeys ? .on : .off
        let description = standardFunctionKeys
            ? "Standard F1–F12 keys are the default — click to use special keys by default"
            : "Special keys are the default — click to use standard F1–F12 keys by default"
        updateStatusButton(image: standardFunctionKeys ? functionKeycap : specialKeycap, description: description)
    }

    private func updateStatusButton(image: NSImage, description: String) {
        guard let button = statusItem?.button, button.image !== image else { return }
        button.image = image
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
        stateRefreshTimer?.invalidate()
        NSApp.terminate(nil)
    }
}