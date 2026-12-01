import Foundation
import Testing
@testable import FolderitDomain
@testable import FolderitServices

struct RecommendationPipelineTests {
    @Test("Finder context service deduplicates by path and keeps newest items first")
    func finderContextServiceDeduplicatesAndSorts() async {
        let provider = StubFinderContextProvider(items: [
            FinderContextItem(title: "Older Docs", path: "/Users/example/Documents", activatedAt: Date(timeIntervalSince1970: 10)),
            FinderContextItem(title: "Desktop", path: "/Users/example/Desktop", activatedAt: Date(timeIntervalSince1970: 20)),
            FinderContextItem(title: "Newer Docs", path: "/Users/example/Documents", activatedAt: Date(timeIntervalSince1970: 30)),
        ])
        let service = FinderContextService(
            provider: provider,
            cache: FinderContextCache(),
            directoryExists: { _ in true }
        )

        let refreshed = await service.refreshCurrentContext()

        #expect(refreshed.map(\.path) == ["/Users/example/Documents", "/Users/example/Desktop"])
        #expect(refreshed.map(\.title) == ["Newer Docs", "Desktop"])
        let latest = await service.latestContext()
        #expect(latest?.path == "/Users/example/Documents")
    }

    @Test("Finder returns every open, accessible, distinct directory")
    func finderContextServiceFiltersMissingDirectories() async {
        let items = (1...7).map { index in
            FinderContextItem(
                title: "Folder \(index)",
                path: "/tmp/folderit-\(index)",
                activatedAt: Date(timeIntervalSince1970: TimeInterval(index))
            )
        } + [
            FinderContextItem(
                title: "Duplicate Newer",
                path: "/tmp/folderit-6",
                activatedAt: Date(timeIntervalSince1970: 20)
            )
        ]
        let provider = StubFinderContextProvider(items: items)
        let existingPaths: Set<String> = [
            "/tmp/folderit-1",
            "/tmp/folderit-2",
            "/tmp/folderit-3",
            "/tmp/folderit-4",
            "/tmp/folderit-5",
            "/tmp/folderit-6",
        ]
        let service = FinderContextService(
            provider: provider,
            cache: FinderContextCache(),
            directoryExists: { existingPaths.contains($0) }
        )

        let refreshed = await service.refreshCurrentContext()

        #expect(refreshed.map(\.path) == [
            "/tmp/folderit-6",
            "/tmp/folderit-5",
            "/tmp/folderit-4",
            "/tmp/folderit-3",
            "/tmp/folderit-2",
            "/tmp/folderit-1",
        ])
        #expect(refreshed.first?.title == "Duplicate Newer")
        #expect(refreshed.count == 6)
    }

    @Test("Recommended items merge by priority and preserve section ordering")
    func recommendedItemsMergeByPriority() async throws {
        let finderService = StubFinderContextService(items: [
            FinderContextItem(title: "Workspace", path: "/Users/example/Workspace", activatedAt: Date(timeIntervalSince1970: 30)),
            FinderContextItem(title: "Downloads", path: "/Users/example/Downloads", activatedAt: Date(timeIntervalSince1970: 20)),
        ])
        let favorites = InMemoryFavoritesRepository(items: [
            FavoriteItem(aliasName: "Fav Workspace", path: "/Users/example/Workspace", orderIndex: 1),
            FavoriteItem(aliasName: "Fav Projects", path: "/Users/example/Projects", orderIndex: 0),
        ])
        let recents = InMemoryRecentsRepository(items: [
            RecentItem(path: "/Users/example/Downloads", title: "Downloads", lastUsedAt: Date(timeIntervalSince1970: 15), useCount: 2, sourceType: .manual),
            RecentItem(path: "/Users/example/Archive", title: "Archive", lastUsedAt: Date(timeIntervalSince1970: 5), useCount: 1, sourceType: .manual),
        ])
        let useCase = GetRecommendedItemsUseCase(
            finderContextService: finderService,
            favoritesRepository: favorites,
            recentsRepository: recents
        )

        let items = await useCase.execute()

        #expect(items.map(\.path) == [
            "/Users/example/Workspace",
            "/Users/example/Downloads",
            "/Users/example/Projects",
            "/Users/example/Archive",
        ])
        #expect(items.map(\.kind) == [.finderContext, .finderContext, .favorite, .recent])
        #expect(items.first?.isDefault == true)
        #expect(items.dropFirst().allSatisfy { !$0.isDefault })
        #expect(items[0].isFavorited)
        #expect(!items[1].isFavorited)
        #expect(items[2].title == "Fav Projects")
        #expect(items[2].isFavorited)
        #expect(items[3].title == "Archive")
    }

    @Test("Finder-owned dialogs suppress unmatched Finder windows to avoid misleading defaults")
    func finderOwnedDialogsSuppressUnmatchedFinderContext() async {
        let finderService = StubFinderContextService(items: [
            FinderContextItem(
                title: "Downloads",
                path: "/Users/example/Downloads",
                activatedAt: Date(timeIntervalSince1970: 30),
                sourceWindowKey: "finder-window-1"
            )
        ])
        let favorites = InMemoryFavoritesRepository(items: [
            FavoriteItem(aliasName: "Projects", path: "/Users/example/Projects", orderIndex: 0)
        ])
        let recents = InMemoryRecentsRepository(items: [
            RecentItem(path: "/Users/example/Archive", title: "Archive", lastUsedAt: Date(timeIntervalSince1970: 10), useCount: 1, sourceType: .manual)
        ])
        let useCase = GetRecommendedItemsUseCase(
            finderContextService: finderService,
            favoritesRepository: favorites,
            recentsRepository: recents
        )
        let dialog = DialogContext(
            id: "dialog-1",
            ownerPID: 10,
            windowID: 42,
            frame: .zero,
            kind: .openPanel,
            appBundleID: "com.apple.finder"
        )

        let items = await useCase.execute(dialog: dialog)

        #expect(items.map(\.path) == ["/Users/example/Projects", "/Users/example/Archive"])
        #expect(items.first?.kind == .favorite)
        #expect(items.first?.isDefault == false)
    }

    @Test("Dialog-matching Finder window is promoted ahead of unrelated Finder context")
    func matchingFinderWindowIsPromoted() async {
        let finderService = StubFinderContextService(items: [
            FinderContextItem(
                title: "Downloads",
                path: "/Users/example/Downloads",
                activatedAt: Date(timeIntervalSince1970: 20),
                sourceWindowKey: "9"
            ),
            FinderContextItem(
                title: "Workspace",
                path: "/Users/example/Workspace",
                activatedAt: Date(timeIntervalSince1970: 10),
                sourceWindowKey: "17"
            ),
        ])
        let useCase = GetRecommendedItemsUseCase(
            finderContextService: finderService,
            favoritesRepository: InMemoryFavoritesRepository(items: []),
            recentsRepository: InMemoryRecentsRepository(items: [])
        )
        let dialog = DialogContext(
            id: "dialog-2",
            ownerPID: 20,
            windowID: 17,
            frame: .zero,
            kind: .openPanel,
            appBundleID: "com.apple.TextEdit"
        )

        let items = await useCase.execute(dialog: dialog)

        #expect(items.map(\.path) == ["/Users/example/Workspace", "/Users/example/Downloads"])
        #expect(items.first?.isDefault == true)
    }



    @Test("Duplicate favorite paths currently collapse into finder-context rows, exposing the seam needed for favorite visuals")
    func duplicateFavoritePathsCollapseIntoFinderRows() async {
        let finderService = StubFinderContextService(items: [
            FinderContextItem(title: "Workspace", path: "/Users/example/Workspace", activatedAt: Date(timeIntervalSince1970: 30)),
        ])
        let favorites = InMemoryFavoritesRepository(items: [
            FavoriteItem(aliasName: "Pinned Workspace", path: "/Users/example/Workspace", orderIndex: 0),
        ])
        let useCase = GetRecommendedItemsUseCase(
            finderContextService: finderService,
            favoritesRepository: favorites,
            recentsRepository: InMemoryRecentsRepository(items: [])
        )

        let items = await useCase.execute()

        #expect(items.count == 1)
        #expect(items.first?.path == "/Users/example/Workspace")
        #expect(items.first?.kind == .finderContext)
        #expect(items.first?.title == "Workspace")
        #expect(items.first?.isFavorited == true)
    }
    @Test("Favorites store persists add and remove with order preserved")
    func favoritesStorePersistsCrud() async throws {
        let url = try makeTemporaryFileURL(named: "favorites.json")
        let store = FavoritesStore(fileURL: url)

        let second = FavoriteItem(aliasName: "Second", path: "/tmp/second", orderIndex: 1)
        let first = FavoriteItem(aliasName: "First", path: "/tmp/first", orderIndex: 0)
        try await store.save(second)
        try await store.save(first)

        var fetched = await store.fetchAll()
        #expect(fetched.map(\.aliasName) == ["First", "Second"])

        try await store.remove(id: first.id)
        fetched = await store.fetchAll()
        #expect(fetched.map(\.aliasName) == ["Second"])
    }

    @Test("Recents store upserts by path and returns newest first")
    func recentsStoreUpsertsAndSorts() async throws {
        let url = try makeTemporaryFileURL(named: "recents.json")
        let store = RecentsStore(fileURL: url, now: {
            Date(timeIntervalSince1970: 100)
        })

        try await store.upsert(path: "/tmp/docs", title: "Docs", sourceType: .manual)
        try await store.upsert(path: "/tmp/notes", title: "Notes", sourceType: .favorite)
        try await store.upsert(path: "/tmp/docs", title: "Docs Updated", sourceType: .finderContext)

        let fetched = await store.fetchAll(limit: 10)
        #expect(fetched.map(\.path) == ["/tmp/docs", "/tmp/notes"])
        #expect(fetched.first?.title == "Docs Updated")
        #expect(fetched.first?.useCount == 2)
        #expect(fetched.first?.sourceType == .finderContext)
    }

    private func makeTemporaryFileURL(named name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(name)
    }
}

private struct StubFinderContextProvider: FinderContextProviding {
    let items: [FinderContextItem]

    func fetchCurrentContext() async throws -> [FinderContextItem] {
        items
    }
}

private struct StubFinderContextService: FinderContextServing {
    let items: [FinderContextItem]

    func refreshCurrentContext() async -> [FinderContextItem] {
        items
    }

    func latestContext() async -> FinderContextItem? {
        items.first
    }
}

private actor InMemoryFavoritesRepository: FavoritesRepository {
    private var items: [FavoriteItem]

    init(items: [FavoriteItem]) {
        self.items = items
    }

    func fetchAll() async -> [FavoriteItem] {
        items
    }

    func save(_ item: FavoriteItem) async throws {
        items.removeAll { $0.id == item.id }
        items.append(item)
    }

    func remove(id: UUID) async throws {
        items.removeAll { $0.id == id }
    }
}

private actor InMemoryRecentsRepository: RecentsRepository {
    private var items: [RecentItem]

    init(items: [RecentItem]) {
        self.items = items
    }

    func fetchAll(limit: Int) async -> [RecentItem] {
        Array(items.prefix(limit))
    }

    func upsert(path: String, title: String, sourceType: RecentSourceType) async throws {
        if let index = items.firstIndex(where: { $0.path == path }) {
            items[index].title = title
            items[index].sourceType = sourceType
            items[index].useCount += 1
        } else {
            items.append(RecentItem(path: path, title: title, sourceType: sourceType))
        }
    }

    func clear() async throws {
        items.removeAll()
    }
}
