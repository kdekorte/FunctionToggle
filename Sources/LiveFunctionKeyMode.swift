import Foundation
import IOKit
import IOKit.hidsystem

enum LiveFunctionKeyMode {
    private static let key = "HIDFKeyMode" as CFString

    struct Failure: LocalizedError {
        let errorDescription: String?

        init(_ message: String) { errorDescription = message }
    }

    static func read() throws -> Bool {
        try withConnection { try read(from: $0) }
    }

    static func write(_ enabled: Bool) throws {
        try withConnection { connection in
            var mode: UInt64 = enabled ? 1 : 0
            let result = IOHIDSetParameter(connection, key, &mode, IOByteCount(MemoryLayout<UInt64>.size))
            try check(result, operation: "Set live function-key mode")
            guard try read(from: connection) == enabled else {
                throw Failure("The live HID setting did not change to the requested value.")
            }
        }
    }

    private static func read(from connection: io_connect_t) throws -> Bool {
        var mode: UInt64 = 0
        var size: IOByteCount = 0
        let result = IOHIDGetParameter(connection, key, IOByteCount(MemoryLayout<UInt64>.size), &mode, &size)
        try check(result, operation: "Read live function-key mode")
        guard size > 0, mode <= 1 else {
            throw Failure("macOS returned an unexpected live function-key mode.")
        }
        return mode == 1
    }

    private static func withConnection<T>(_ action: (io_connect_t) throws -> T) throws -> T {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOHIDSystem"))
        guard service != 0 else { throw Failure("IOHIDSystem was not found.") }
        defer { IOObjectRelease(service) }

        var connection: io_connect_t = 0
        let result = IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connection)
        try check(result, operation: "Open IOHIDSystem for parameter access")
        defer { IOServiceClose(connection) }
        return try action(connection)
    }

    private static func check(_ result: kern_return_t, operation: String) throws {
        guard result == KERN_SUCCESS else {
            throw Failure("\(operation) failed (\(String(format: "0x%08x", UInt32(bitPattern: result)))).")
        }
    }
}