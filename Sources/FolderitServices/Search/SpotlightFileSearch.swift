import CoreServices
import FolderitDomain
import Foundation

public enum SpotlightSearchError: LocalizedError, Sendable {
    case unavailable
    case timedOut
    case permissionDenied

    public var errorDescription: String? {
        let language = FolderitLanguage.current
        return switch self {
        case .unavailable: language.text("error.spotlightUnavailable")
        case .timedOut: language.text("error.spotlightTimeout")
        case .permissionDenied: language.text("error.searchPermissionDenied")
        }
    }
}

public struct SpotlightFileSearch: Sendable {
    public init() {}

    public func search(
        query text: String,
        directoriesOnly: Bool = false,
        allowedFileExtensions: Set<String>? = nil
    ) async throws -> [URL] {
        try Task.checkCancellation()
        guard !text.isEmpty else { return [] }
        let extensions = allowedFileExtensions?.map { $0.lowercased() }
        let expression = Self.expression(text: text, directoriesOnly: directoriesOnly, extensions: extensions)
        guard let query = MDQueryCreate(nil, expression as CFString, nil, nil) else {
            throw SpotlightSearchError.unavailable
        }
        MDQuerySetSearchScope(query, [kMDQueryScopeAllIndexed as String] as CFArray, 0)
        MDQuerySetMaxCount(query, 512)
        MDQuerySetDispatchQueue(query, DispatchQueue(label: "Folderit.Spotlight"))
        guard MDQueryExecute(query, 0) else { throw SpotlightSearchError.unavailable }
        defer { MDQueryStop(query) }

        let deadline = ContinuousClock.now + .seconds(8)
        while !MDQueryIsGatheringComplete(query) {
            guard ContinuousClock.now < deadline else { throw SpotlightSearchError.timedOut }
            try await Task.sleep(for: .milliseconds(20))
        }

        var results: [URL] = []
        var denied = false
        for index in 0..<MDQueryGetResultCount(query) {
            try Task.checkCancellation()
            guard let result = MDQueryGetResultAtIndex(query, index) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(result).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(item, kMDItemPath) as? String else { continue }
            let url = URL(fileURLWithPath: path)
            // Spotlight treats several characters as wildcards. Return only literal matches.
            guard url.lastPathComponent.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil else { continue }
            do {
                let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isReadableKey])
                let directory = values.isDirectory == true && values.isPackage != true
                if directoriesOnly && !directory { continue }
                if let extensions, !directory, !extensions.contains(url.pathExtension.lowercased()) { continue }
                guard values.isReadable == true else {
                    denied = true
                    continue
                }
                // Finder presents document packages as files. Preserve that
                // distinction in the URL used for both the row and navigation.
                results.append(URL(fileURLWithPath: path, isDirectory: directory))
            } catch let error as CocoaError where error.code == .fileReadNoPermission {
                denied = true
            } catch let error as CocoaError where [.fileReadNoSuchFile, .fileNoSuchFile].contains(error.code) {
                // The index can outlive the item.
                continue
            }
            if results.count == 100 { break }
        }
        if results.isEmpty && denied { throw SpotlightSearchError.permissionDenied }
        return results
    }

    private static func expression(text: String, directoriesOnly: Bool, extensions: [String]?) -> String {
        func literal(_ string: String) -> String {
            string.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "*", with: "\\*")
        }
        let name = "kMDItemFSName == \"*\(literal(text))*\"cd"
        let folder = "kMDItemContentType == 'public.folder' || kMDItemContentType == 'public.volume'"
        guard !directoriesOnly, let extensions, !extensions.isEmpty else {
            return directoriesOnly || extensions != nil ? "(\(name)) && (\(folder))" : name
        }
        let types = extensions.map { "kMDItemFSName == \"*.\(literal($0))\"c" }
        return "(\(name)) && (\(([folder] + types).joined(separator: " || ")))"
    }
}
