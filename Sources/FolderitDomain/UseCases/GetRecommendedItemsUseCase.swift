import Foundation

public struct GetRecommendedItemsUseCase: Sendable {
    private let finderContextService: any FinderContextServing
    private let favoritesRepository: any FavoritesRepository
    private let recentsRepository: any RecentsRepository

    public init(
        finderContextService: any FinderContextServing,
        favoritesRepository: any FavoritesRepository,
        recentsRepository: any RecentsRepository
    ) {
        self.finderContextService = finderContextService
        self.favoritesRepository = favoritesRepository
        self.recentsRepository = recentsRepository
    }

    public func execute(
        dialog: DialogContext? = nil,
        includeFinderContext: Bool = true,
        recentsLimit: Int = 20
    ) async -> [OverlayItem] {
        async let finderContextsTask: [FinderContextItem] = includeFinderContext ? finderContextService.refreshCurrentContext() : []
        async let favoritesTask = favoritesRepository.fetchAll()
        async let recentsTask = recentsRepository.fetchAll(limit: recentsLimit)

        let finderContexts = prioritizedFinderContexts(await finderContextsTask, dialog: dialog)
        let favorites = await favoritesTask.sorted { $0.orderIndex < $1.orderIndex }
        let recents = await recentsTask.sorted { $0.lastUsedAt > $1.lastUsedAt }
        let favoritePaths = Set(favorites.map { normalize(path: $0.path) })

        var seen = Set<String>()
        var result: [OverlayItem] = []

        for (index, item) in finderContexts.enumerated() {
            appendIfNeeded(
                OverlayItem(
                    id: "finder:\(normalize(path: item.path))",
                    title: displayTitle(forFinderContext: item),
                    subtitle: subtitle(for: item.path),
                    path: item.path,
                    kind: .finderContext,
                    isDefault: index == 0,
                    isFavorited: favoritePaths.contains(normalize(path: item.path))
                ),
                seen: &seen,
                result: &result
            )
        }

        for item in favorites {
            appendIfNeeded(
                OverlayItem(
                    id: "favorite:\(item.id.uuidString)",
                    title: item.aliasName,
                    subtitle: subtitle(for: item.path),
                    path: item.path,
                    kind: .favorite,
                    isDefault: false,
                    isFavorited: true
                ),
                seen: &seen,
                result: &result
            )
        }

        for item in recents {
            appendIfNeeded(
                OverlayItem(
                    id: "recent:\(item.id.uuidString)",
                    title: displayTitle(forRecent: item),
                    subtitle: subtitle(for: item.path),
                    path: item.path,
                    kind: .recent,
                    isDefault: false,
                    isFavorited: favoritePaths.contains(normalize(path: item.path))
                ),
                seen: &seen,
                result: &result
            )
        }

        return result
    }

    private func prioritizedFinderContexts(_ items: [FinderContextItem], dialog: DialogContext?) -> [FinderContextItem] {
        guard let dialog else { return items }

        let dialogWindowKey = String(dialog.windowID)
        let matchingItems = items.filter { $0.sourceWindowKey == dialogWindowKey }

        if !matchingItems.isEmpty {
            let remainingItems = items.filter { $0.sourceWindowKey != dialogWindowKey }
            return matchingItems + remainingItems
        }

        if dialog.appBundleID == "com.apple.finder" {
            return []
        }

        return items
    }

    private func appendIfNeeded(_ item: OverlayItem, seen: inout Set<String>, result: inout [OverlayItem]) {
        let normalizedPath = normalize(path: item.path)
        guard seen.insert(normalizedPath).inserted else { return }
        result.append(item)
    }

    private func displayTitle(forFinderContext item: FinderContextItem) -> String {
        if item.title.isEmpty {
            return URL(fileURLWithPath: item.path).lastPathComponent
        }
        return item.title
    }

    private func displayTitle(forRecent item: RecentItem) -> String {
        if item.title.isEmpty {
            return URL(fileURLWithPath: item.path).lastPathComponent
        }
        return item.title
    }

    private func subtitle(for path: String) -> String {
        let url = URL(fileURLWithPath: path)
        return url.deletingLastPathComponent().path
    }

    private func normalize(path: String) -> String {
        NSString(string: path).standardizingPath
    }
}
