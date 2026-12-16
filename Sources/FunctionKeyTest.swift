import CoreGraphics
import Foundation

private let functionKeyNames: [UInt16: String] = [
    122: "F1", 120: "F2", 99: "F3", 118: "F4",
    96: "F5", 97: "F6", 98: "F7", 100: "F8",
    101: "F9", 109: "F10", 103: "F11", 111: "F12"
]

private final class KeyEventRecorder {
    private let lock = NSLock()
    private var phase = "Idle"
    private var counts: [String: [String: Int]] = [:]

    func start(_ phaseName: String) {
        lock.lock()
        phase = phaseName
        if counts[phaseName] == nil {
            counts[phaseName] = [:]
        }
        lock.unlock()

        fputs("\n--- Recording \(phaseName) ---\n", stderr)
    }

    func stop() {
        lock.lock()
        phase = "Idle"
        lock.unlock()
    }

    func record(keyName: String) {
        lock.lock()
        defer { lock.unlock() }
        guard phase != "Idle" else { return }
        counts[phase, default: [:]][keyName, default: 0] += 1
        fputs("\(phase): \(keyName) key-down\n", stderr)
    }

    func printSummary() {
        lock.lock()
        let snapshot = counts
        lock.unlock()

        for phaseName in ["Before toggle", "After toggle"] {
            let phaseCounts = snapshot[phaseName] ?? [:]
            let total = phaseCounts.values.reduce(0, +)
            print("\n\(phaseName): \(total) F-key event(s)")
            if total == 0 {
                print("  No F1–F12 key-down events observed.")
            } else {
                for key in functionKeyNames.values.sorted(by: { $0 < $1 }) {
                    if let count = phaseCounts[key], count > 0 {
                        print("  \(key): \(count)")
                    }
                }
            }
        }
    }
}

private let recorder = KeyEventRecorder()

private func keyboardEventTap(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if type == .keyDown {
        let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
        if let keyName = functionKeyNames[keyCode] {
            recorder.record(keyName: keyName)
        }
    }
    return Unmanaged.passUnretained(event)
}

private func startEventTap() -> CFMachPort? {
    var mask = CGEventMask(0)
    mask |= (CGEventMask(1) << CGEventType.keyDown.rawValue)

    guard let tap = CGEvent.tapCreate(
        tap: .cgSessionEventTap,
        place: .headInsertEventTap,
        options: .listenOnly,
        eventsOfInterest: mask,
        callback: keyboardEventTap,
        userInfo: nil
    ) else {
        return nil
    }

    let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
    CGEvent.tapEnable(tap: tap, enable: true)
    CFRunLoopRun()
    return tap
}

private func readFunctionKeyPreference() -> String {
    let process = Process()
    let output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
    process.arguments = ["read", "-g", "com.apple.keyboard.fnState"]
    process.standardOutput = output
    process.standardError = Pipe()

    do {
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0,
              let value = String(data: data, encoding: .utf8) else {
            return "unavailable"
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    } catch {
        return "unavailable"
    }
}

guard CGPreflightListenEventAccess() || CGRequestListenEventAccess() else {
    fputs("Input Monitoring permission is required to observe F1–F12 key events.\n", stderr)
    fputs("Allow FunctionKeyTest in System Settings > Privacy & Security > Input Monitoring, then quit and rerun it.\n", stderr)
    exit(1)
}

let ready = DispatchSemaphore(value: 0)
Thread {
    ready.signal()
    _ = startEventTap()
}.start()
ready.wait()
Thread.sleep(forTimeInterval: 0.25)

print("FunctionKeyTest — records only F1–F12 key-downs; it does not capture typed text or change keys.")
print("fnState now: \(readFunctionKeyPreference()) (1 = standard function keys; 0 = special-key mode)")
print("\nPress Return to start the BEFORE phase.")
guard readLine() != nil else { exit(0) }
recorder.start("Before toggle")
print("Press F1–F12 a few times. Press Return here to stop this phase.")
guard readLine() != nil else { exit(0) }
recorder.stop()
print("\nNow click the FunctionToggle menu-bar icon once, then return here.")
print("Press Return to start the AFTER phase.")
guard readLine() != nil else { exit(0) }
print("fnState now: \(readFunctionKeyPreference()) (1 = standard function keys; 0 = special-key mode)")
recorder.start("After toggle")
print("Press the same F1–F12 keys. Press Return here to finish.")
guard readLine() != nil else { exit(0) }
recorder.stop()
recorder.printSummary()
print("\nCompare both fnState values and F-key event counts. Special/media-key events are not recorded by this F-key-only test.")