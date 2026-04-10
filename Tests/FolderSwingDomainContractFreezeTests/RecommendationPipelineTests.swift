import Foundation
import Testing
@testable import FolderSwingDomain
@testable import FolderSwingServices

struct RecommendationPipelineTests {
    @Test("Finder context service deduplicates by path and keeps newest items first")
    func finderContextServiceDeduplicatesAndSorts() async {
        let provider = StubFinderContextProvider(items: [
            FinderContextItem(title: "Older Docs", path: "/Users/lcc/Documents", activatedAt: Date(timeIntervalSince1970: 10)),
            FinderContextItem(title: "Desktop", path: "/Users/lcc/Desktop", activatedAt: Date(timeIntervalSince1970: 20)),
            FinderContextItem(title: "Newer Docs", path: "/Users/lcc/Documents", activatedAt: Date(timeIntervalSince1970: 30)),
        ])
        let service = FinderContextService(provider: provider, cache: FinderContextCache())

        let refreshed = await service.refreshCurrentContext()

        #expect(refreshed.map(\.path) == ["/Users/lcc/Documents", "/Users/lcc/Desktop"])
        #expect(refreshed.map(\.title) == ["Newer Docs", "Desktop"])
        let latest = await service.latestContext()
        #expect(latest?.path == "/Users/lcc/Documents")
    }

    @Test("Recommended items merge by priority and preserve section ordering")
    func recommendedItemsMergeByPriority() async throws {
        let finderService = StubFinderContextService(items: [
            FinderContextItem(title: "Workspace", path: "/Users/lcc/Workspace", activatedAt: Date(timeIntervalSince1970: 30)),
            FinderContextItem(title: "Downloads", path: "/Users/lcc/Downloads", activatedAt: Date(timeIntervalSince1970: 20)),
        ])
        let favorites = InMemoryFavoritesRepository(items: [
            FavoriteItem(aliasName: "Fav Workspace", path: "/Users/lcc/Workspace", orderIndex: 1),
            FavoriteItem(aliasName: "Fav Projects", path: "/Users/lcc/Projects", orderIndex: 0),
        ])
        let recents = InMemoryRecentsRepository(items: [
            RecentItem(path: "/Users/lcc/Downloads", title: "Downloads", lastUsedAt: Date(timeIntervalSince1970: 15), useCount: 2, sourceType: .manual),
            RecentItem(path: "/Users/lcc/Archive", title: "Archive", lastUsedAt: Date(timeIntervalSince1970: 5), useCount: 1, sourceType: .manual),
        ])
        let useCase = GetRecommendedItemsUseCase(
            finderContextService: finderService,
            favoritesRepository: favorites,
            recentsRepository: recents
        )

        let items = await useCase.execute()

        #expect(items.map(\.path) == [
            "/Users/lcc/Workspace",
            "/Users/lcc/Downloads",
            "/Users/lcc/Projects",
            "/Users/lcc/Archive",
        ])
        #expect(items.map(\.kind) == [.finderContext, .finderContext, .favorite, .recent])
        #expect(items.first?.isDefault == true)
        #expect(items.dropFirst().allSatisfy { !$0.isDefault })
        #expect(items[2].title == "Fav Projects")
        #expect(items[3].title == "Archive")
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
