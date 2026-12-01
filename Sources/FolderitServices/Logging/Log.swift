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

        let sanitizedMetadata = Self.sanitizedMetadata(metadata)
        sanitizedMetadata.forEach { payload[$0.key] = $0.value }

        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
           let line = String(data: data, encoding: .utf8) {
            FileHandle.standardOutput.write(Data((line + "\n").utf8))
        } else {
            print("[\(level.rawValue.uppercased())] \(message) \(sanitizedMetadata)")
        }
    }

    public static func sanitizedMetadata(_ metadata: [String: String]) -> [String: String] {
        metadata.mapValues(redactPathLikeValues)
    }

    private static func redactPathLikeValues(_ value: String) -> String {
        let parts = value.components(separatedBy: " | ")
        if parts.count > 1 {
            return parts.map(redactSinglePathLikeValue).joined(separator: " | ")
        }
        return redactSinglePathLikeValue(value)
    }

    private static func redactSinglePathLikeValue(_ value: String) -> String {
        guard value.hasPrefix("/") || value.hasPrefix("~") else {
            return value
        }

        let expanded = NSString(string: value).expandingTildeInPath
        let lastComponent = URL(fileURLWithPath: expanded).lastPathComponent
        return lastComponent.isEmpty ? "<redacted-path>" : "<redacted-path:\(lastComponent)>"
    }
}
