import CoreFoundation
import Foundation

/// Read the standard Open/Save panel's recent places in its own order.
/// AppKit owns this preference. Folderit never writes to the system history.
public enum FilePanelRecentDirectories {
    public static func load() async throws -> [URL] {
        let domain = "com.apple.appkit.xpc.openAndSavePanelService" as CFString
        guard CFPreferencesAppSynchronize(domain) else { throw CocoaError(.fileReadUnknown) }
        let value = CFPreferencesCopyAppValue("NSOSPRecentPlaces" as CFString, domain)
            ?? CFPreferencesCopyAppValue("NSNavRecentPlaces" as CFString, domain)
        guard let value else { return [] }
        guard let records = value as? [Any] else { throw CocoaError(.propertyListReadCorrupt) }
        return try directories(from: records)
    }

    static func directories(from records: [Any]) throws -> [URL] {
        var results = [URL]()
        for entry in records {
            try Task.checkCancellation()
            let url: URL
            if let bookmark = entry as? Data {
                var stale = false
                do {
                    url = try URL(resolvingBookmarkData: bookmark, options: [.withoutMounting, .withoutUI],
                                  relativeTo: nil, bookmarkDataIsStale: &stale)
                } catch let error as CocoaError where [.fileNoSuchFile, .fileReadNoSuchFile, .fileReadNoPermission].contains(error.code) {
                    continue
                }
            } else if let path = entry as? String {
                if path.hasPrefix("file:"), let parsed = URL(string: path), parsed.isFileURL {
                    url = parsed
                } else if path.hasPrefix("/") || path.hasPrefix("~/") {
                    url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                } else {
                    throw CocoaError(.propertyListReadCorrupt)
                }
            } else {
                throw CocoaError(.propertyListReadCorrupt)
            }
            var directory: ObjCBool = false
            guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &directory),
                  directory.boolValue else { continue }
            results.append(URL(fileURLWithPath: url.path, isDirectory: true))
        }
        return results
    }
}
