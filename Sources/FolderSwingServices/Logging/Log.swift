import Foundation

public enum LogLevel: String, Sendable {
    case info
    case warning
    case error
}

public actor Log {
    public init() {}

    public func record(_ level: LogLevel, _ message: String, metadata: [String: String] = [:]) {
        var payload: [String: String] = [
            "level": level.rawValue,
            "message": message,
            "timestamp": ISO8601DateFormatter().string(from: .now),
        ]

        metadata.forEach { payload[$0.key] = $0.value }

        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
           let line = String(data: data, encoding: .utf8) {
            print(line)
        } else {
            print("[\(level.rawValue.uppercased())] \(message) \(metadata)")
        }
    }
}
