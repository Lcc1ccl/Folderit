import Foundation

public struct ToggleFavoriteUseCase: Sendable {
    public enum Result: Equatable, Sendable {
        case saved
        case removed
    }

    private let favoritesRepository: any FavoritesRepository

    public init(favoritesRepository: any FavoritesRepository) {
        self.favoritesRepository = favoritesRepository
    }

    public func execute(item: OverlayItem) async throws -> Result {
        let favorites = await favoritesRepository.fetchAll()
        let normalizedPath = normalize(path: item.path)

        if let existing = favorites.first(where: { normalize(path: $0.path) == normalizedPath }) {
            try await favoritesRepository.remove(id: existing.id)
            return .removed
        }

        let nextOrderIndex = favorites.map(\.orderIndex).max().map { $0 + 1 } ?? 0
        let favorite = FavoriteItem(aliasName: item.title, path: item.path, orderIndex: nextOrderIndex)
        try await favoritesRepository.save(favorite)
        return .saved
    }

    private func normalize(path: String) -> String {
        NSString(string: path).standardizingPath
    }
}
