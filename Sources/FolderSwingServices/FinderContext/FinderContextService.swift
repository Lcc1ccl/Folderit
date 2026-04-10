import FolderSwingDomain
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

public final class FinderContextService: FinderContextServing, Sendable {
    private let provider: any FinderContextProviding
    private let cache: FinderContextCache

    public init(provider: any FinderContextProviding, cache: FinderContextCache = FinderContextCache()) {
        self.provider = provider
        self.cache = cache
    }

    public func refreshCurrentContext() async -> [FinderContextItem] {
        do {
            let refreshed = try await provider.fetchCurrentContext()
            let normalized = Self.deduplicatedAndSorted(refreshed)
            await cache.replace(with: normalized)
            return normalized
        } catch {
            return await cache.all()
        }
    }

    public func latestContext() async -> FinderContextItem? {
        await cache.latest()
    }

    private static func deduplicatedAndSorted(_ items: [FinderContextItem]) -> [FinderContextItem] {
        let sorted = items.sorted { lhs, rhs in
            if lhs.activatedAt != rhs.activatedAt {
                return lhs.activatedAt > rhs.activatedAt
            }
            return lhs.path < rhs.path
        }

        var seen = Set<String>()
        var result: [FinderContextItem] = []

        for item in sorted {
            let normalizedPath = normalize(path: item.path)
            guard seen.insert(normalizedPath).inserted else { continue }
            result.append(item)
        }

        return result
    }

    private static func normalize(path: String) -> String {
        NSString(string: path).standardizingPath
    }
}
