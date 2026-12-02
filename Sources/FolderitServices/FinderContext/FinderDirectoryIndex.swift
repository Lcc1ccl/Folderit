import Foundation

actor FinderDirectoryIndex {
    private let directory: URL
    private var revision: Revision?
    private var entries: [URL] = []
    private var previousQuery: String?
    private var previousMatches: [URL] = []

    private struct Revision: Equatable {
        let modified: Date?
        let showsHidden: Bool
    }

    init(directory: URL) {
        self.directory = directory
    }

    func matches(_ query: String) throws -> [URL] {
        let modified = try FileManager.default.attributesOfItem(atPath: directory.path)[.modificationDate] as? Date
        let hidden = CFPreferencesCopyAppValue("AppleShowAllFiles" as CFString, "com.apple.finder" as CFString)
        let next = Revision(modified: modified, showsHidden: (hidden as? NSNumber)?.boolValue == true)
        if revision != next || next.modified == nil {
            let keys: Set<URLResourceKey> = [.isHiddenKey, .isDirectoryKey, .isPackageKey]
            let contents = try FileManager.default.contentsOfDirectory(at: directory,
                includingPropertiesForKeys: Array(keys), options: next.showsHidden ? [] : [.skipsHiddenFiles])
            var visible: [URL] = []
            for url in contents {
                try Task.checkCancellation()
                do {
                    let properties = try url.resourceValues(forKeys: keys)
                    guard next.showsHidden || properties.isHidden != true else { continue }
                    visible.append(URL(fileURLWithPath: url.path,
                                       isDirectory: properties.isDirectory == true && properties.isPackage != true))
                } catch let error as CocoaError where [.fileReadNoSuchFile, .fileNoSuchFile].contains(error.code) {
                    // The directory changed during enumeration.
                    continue
                }
            }
            entries = visible.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            revision = next
            previousQuery = nil
        }
        guard !query.isEmpty else { return [] }
        if previousQuery == query { return previousMatches }
        var exact: [URL] = [], prefix: [URL] = [], contains: [URL] = []
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        for url in entries {
            try Task.checkCancellation()
            let name = url.lastPathComponent
            if name.compare(query, options: options) == .orderedSame { exact.append(url) }
            else if name.range(of: query, options: options.union(.anchored)) != nil { prefix.append(url) }
            else if name.range(of: query, options: options) != nil { contains.append(url) }
        }
        previousQuery = query
        previousMatches = exact + prefix + contains
        return previousMatches
    }
}
