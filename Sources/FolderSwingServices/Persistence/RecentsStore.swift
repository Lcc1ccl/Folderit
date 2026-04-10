import FolderSwingDomain
import Foundation

public actor RecentsStore: RecentsRepository {
    private let fileURL: URL
    private let now: @Sendable () -> Date
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(fileURL: URL, now: @escaping @Sendable () -> Date = Date.init) {
        self.fileURL = fileURL
        self.now = now
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    public func fetchAll(limit: Int) async -> [RecentItem] {
        Array(sort(load()).prefix(limit))
    }

    public func upsert(path: String, title: String, sourceType: RecentSourceType) async throws {
        let timestamp = now()
        let normalizedPath = normalize(path: path)
        var items = load()

        if let index = items.firstIndex(where: { normalize(path: $0.path) == normalizedPath }) {
            items[index].path = path
            items[index].title = title
            items[index].lastUsedAt = timestamp
            items[index].useCount += 1
            items[index].sourceType = sourceType
        } else {
            items.append(
                RecentItem(
                    path: path,
                    title: title,
                    lastUsedAt: timestamp,
                    useCount: 1,
                    sourceType: sourceType
                )
            )
        }

        try persist(sort(items))
    }

    public func clear() async throws {
        try persist([])
    }

    private func load() -> [RecentItem] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return []
        }
        return (try? decoder.decode([RecentItem].self, from: data)) ?? []
    }

    private func persist(_ items: [RecentItem]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try encoder.encode(items)
        try data.write(to: fileURL, options: .atomic)
    }

    private func sort(_ items: [RecentItem]) -> [RecentItem] {
        items.sorted { lhs, rhs in
            if lhs.lastUsedAt != rhs.lastUsedAt {
                return lhs.lastUsedAt > rhs.lastUsedAt
            }
            if lhs.useCount != rhs.useCount {
                return lhs.useCount > rhs.useCount
            }
            return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
        }
    }

    private func normalize(path: String) -> String {
        NSString(string: path).standardizingPath
    }
}
