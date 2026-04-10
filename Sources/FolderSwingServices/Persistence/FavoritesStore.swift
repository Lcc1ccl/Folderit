import FolderSwingDomain
import Foundation

public actor FavoritesStore: FavoritesRepository {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(fileURL: URL) {
        self.fileURL = fileURL
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    public func fetchAll() async -> [FavoriteItem] {
        let items = load()
        return sort(items)
    }

    public func save(_ item: FavoriteItem) async throws {
        var items = load()
        items.removeAll { $0.id == item.id }
        items.append(item)
        try persist(sort(items))
    }

    public func remove(id: UUID) async throws {
        var items = load()
        items.removeAll { $0.id == id }
        try persist(sort(items))
    }

    private func load() -> [FavoriteItem] {
        guard let data = try? Data(contentsOf: fileURL) else {
            return []
        }
        return (try? decoder.decode([FavoriteItem].self, from: data)) ?? []
    }

    private func persist(_ items: [FavoriteItem]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try encoder.encode(items)
        try data.write(to: fileURL, options: .atomic)
    }

    private func sort(_ items: [FavoriteItem]) -> [FavoriteItem] {
        items.sorted { lhs, rhs in
            if lhs.orderIndex != rhs.orderIndex {
                return lhs.orderIndex < rhs.orderIndex
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.aliasName.localizedStandardCompare(rhs.aliasName) == .orderedAscending
        }
    }
}
