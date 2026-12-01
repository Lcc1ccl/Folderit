import FolderitDomain
import Foundation

public protocol FinderContextProviding: Sendable {
    func fetchCurrentContext() async throws -> [FinderContextItem]
}

public struct NullFinderContextProvider: FinderContextProviding {
    public init() {}

    public func fetchCurrentContext() async throws -> [FinderContextItem] {
        []
    }
}

public actor FinderContextService: FinderContextServing {
    private let provider: any FinderContextProviding
    private let cache: FinderContextCache
    private var revision = 0
    private var focusedWindows: [String] = []
    private let directoryExists: @Sendable (String) -> Bool
    private let logger: Log?

    public init(
        provider: any FinderContextProviding,
        cache: FinderContextCache = FinderContextCache(),
        directoryExists: @escaping @Sendable (String) -> Bool = FinderContextService.defaultDirectoryExists,
        logger: Log? = nil
    ) {
        self.provider = provider
        self.cache = cache
        self.directoryExists = directoryExists
        self.logger = logger
    }

    public func refreshCurrentContext() async -> [FinderContextItem] {
        do { return try await readOpenDirectories() }
        catch { return [] }
    }

    public func readOpenDirectories() async throws -> [FinderContextItem] {
        revision += 1
        let startedAtRevision = revision
        do {
            let refreshed = try await provider.fetchCurrentContext()
            guard startedAtRevision == revision else { throw CancellationError() }
            let openKeys = Set(refreshed.compactMap(\.sourceWindowKey))
            focusedWindows.removeAll { !openKeys.contains($0) }
            let normalized = Self.deduplicatedAndSorted(
                refreshed, focusOrder: focusedWindows,
                directoryExists: directoryExists
            )
            await cache.replace(with: normalized)
            await logger?.record(.info, "finder_context_refresh_succeeded", metadata: [
                "count": "\(normalized.count)",
            ])
            return normalized
        } catch {
            guard startedAtRevision == revision else { throw CancellationError() }
            await cache.replace(with: [])
            await logger?.record(.warning, "finder_context_refresh_failed", metadata: [
                "error": String(describing: error),
            ])
            throw error
        }
    }

    public func latestContext() async -> FinderContextItem? {
        await cache.latest()
    }

    public func recordFocus(windowID: String) {
        guard focusedWindows.first != windowID else { return }
        focusedWindows.removeAll { $0 == windowID }
        focusedWindows.insert(windowID, at: 0)
    }

    static func deduplicatedAndSorted(
        _ items: [FinderContextItem],
        focusOrder: [String] = [],
        directoryExists: @Sendable (String) -> Bool = defaultDirectoryExists
    ) -> [FinderContextItem] {
        // Finder enumerates windows front-to-back. A stable sort retains that order
        // within a snapshot and supports providers with individual focus timestamps.
        var order = focusOrder
        if let front = items.first?.sourceWindowKey {
            order.removeAll { $0 == front }
            order.insert(front, at: 0)
        }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let sorted = items.sorted { lhs, rhs in
            let left = lhs.sourceWindowKey.flatMap { rank[$0] } ?? .max
            let right = rhs.sourceWindowKey.flatMap { rank[$0] } ?? .max
            return left == right ? lhs.activatedAt > rhs.activatedAt : left < right
        }

        var seen = Set<String>()
        var result: [FinderContextItem] = []

        for item in sorted {
            let normalizedPath = normalize(path: item.path)
            guard directoryExists(normalizedPath) else { continue }
            guard seen.insert(normalizedPath).inserted else { continue }
            result.append(item)
        }

        return result
    }

    public static func defaultDirectoryExists(path: String) -> Bool {
        var isDirectory = ObjCBool(false)
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue && FileManager.default.isReadableFile(atPath: path)
            && FileManager.default.isExecutableFile(atPath: path)
    }

    private static func normalize(path: String) -> String {
        NSString(string: path).standardizingPath
    }
}
