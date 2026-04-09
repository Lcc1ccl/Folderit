import Foundation

public protocol FavoritesRepository: Sendable {
    func fetchAll() async -> [FavoriteItem]
    func save(_ item: FavoriteItem) async throws
    func remove(id: UUID) async throws
}

public protocol RecentsRepository: Sendable {
    func fetchAll(limit: Int) async -> [RecentItem]
    func upsert(path: String, title: String, sourceType: RecentSourceType) async throws
    func clear() async throws
}
