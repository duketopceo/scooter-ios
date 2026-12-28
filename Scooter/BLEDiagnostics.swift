import Foundation

/// Opt-in raw BLE diagnostics for live protocol work. Enable by launching with `-bleDebug`.
/// Writes to stdout (for `devicectl device process launch --console`) and Documents/ble-debug.log.
enum BLEDiagnostics {
#if DEBUG
    static let isEnabled = true
#else
    static let isEnabled = ProcessInfo.processInfo.arguments.contains("-bleDebug")
#endif
    private static let lock = NSLock()
    private static var didStart = false
    private static let logURL: URL? = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask).first?
        .appendingPathComponent("ble-debug.log")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    static func log(_ message: @autoclosure () -> String) {
        guard isEnabled else { return }
        let line = "SCOOTERDBG \(stamp.string(from: Date())) \(message())\n"
        guard let data = line.data(using: .utf8) else { return }
        lock.lock()
        defer { lock.unlock() }
        if !didStart {
            didStart = true
            if let logURL { try? Data().write(to: logURL, options: .atomic) }
        }
        FileHandle.standardOutput.write(data)
        if let logURL, let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }
}
