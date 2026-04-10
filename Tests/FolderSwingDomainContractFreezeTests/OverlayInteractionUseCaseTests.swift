import Foundation
import Testing
@testable import FolderSwingDomain

struct OverlayInteractionUseCaseTests {
    @Test("ApplySelectedPathUseCase applies and records recents on success")
    func applySelectedPathRecordsRecent() async throws {
        let transfer = RecordingPathTransferService()
        let recents = RecordingRecentsRepository()
        let useCase = ApplySelectedPathUseCase(
            pathTransferService: transfer,
            recordRecentUseCase: RecordRecentUseCase(recentsRepository: recents)
        )
        let dialog = DialogContext(
            id: "dialog-1",
            ownerPID: 123,
            windowID: 7,
            frame: .zero,
            kind: .openPanel,
            appBundleID: "com.example.app"
        )
        let item = OverlayItem(
            id: "finder:/Users/lcc/Workspace",
            title: "Workspace",
            subtitle: "/Users/lcc",
            path: "/Users/lcc/Workspace",
            kind: .finderContext,
            isDefault: true
        )

        try await useCase.execute(item: item, dialog: dialog)

        #expect(await transfer.appliedPath == "/Users/lcc/Workspace")
        #expect(await recents.lastUpsert?.path == "/Users/lcc/Workspace")
        #expect(await recents.lastUpsert?.sourceType == .finderContext)
    }

    @Test("ApplySelectedPathUseCase does not record recents when apply fails")
    func applySelectedPathSkipsRecentOnFailure() async {
        let transfer = FailingPathTransferService()
        let recents = RecordingRecentsRepository()
        let useCase = ApplySelectedPathUseCase(
            pathTransferService: transfer,
            recordRecentUseCase: RecordRecentUseCase(recentsRepository: recents)
        )
        let dialog = DialogContext(
            id: "dialog-1",
            ownerPID: 123,
            windowID: 7,
            frame: .zero,
            kind: .openPanel,
            appBundleID: "com.example.app"
        )
        let item = OverlayItem(
            id: "favorite:/Users/lcc/Projects",
            title: "Projects",
            subtitle: "/Users/lcc",
            path: "/Users/lcc/Projects",
            kind: .favorite,
            isDefault: false
        )

        await #expect(throws: FolderSwingError.self) {
            try await useCase.execute(item: item, dialog: dialog)
        }

        #expect(await recents.lastUpsert == nil)
    }

    @Test("ToggleFavoriteUseCase saves new favorite and removes existing one by path")
    func toggleFavoriteSavesAndRemoves() async throws {
        let repository = InMemoryFavoriteToggleRepository()
        let useCase = ToggleFavoriteUseCase(favoritesRepository: repository)
        let item = OverlayItem(
            id: "finder:/Users/lcc/Workspace",
            title: "Workspace",
            subtitle: "/Users/lcc",
            path: "/Users/lcc/Workspace",
            kind: .finderContext,
            isDefault: true
        )

        let firstResult = try await useCase.execute(item: item)
        #expect(firstResult == .saved)
        #expect(await repository.items.count == 1)
        #expect(await repository.items.first?.aliasName == "Workspace")

        let secondResult = try await useCase.execute(item: item)
        #expect(secondResult == .removed)
        #expect(await repository.items.isEmpty)
    }
}

private actor RecordingPathTransferService: PathTransferServing {
    private(set) var appliedPath: String?

    func applyDirectory(_ url: URL, to dialog: DialogContext) async throws {
        appliedPath = url.path
    }
}

private actor FailingPathTransferService: PathTransferServing {
    func applyDirectory(_ url: URL, to dialog: DialogContext) async throws {
        throw FolderSwingError.pathApplyFailed(.injectionFailed)
    }
}

private actor RecordingRecentsRepository: RecentsRepository {
    struct Upsert: Equatable {
        let path: String
        let title: String
        let sourceType: RecentSourceType
    }

    private(set) var lastUpsert: Upsert?

    func fetchAll(limit: Int) async -> [RecentItem] {
        []
    }

    func upsert(path: String, title: String, sourceType: RecentSourceType) async throws {
        lastUpsert = Upsert(path: path, title: title, sourceType: sourceType)
    }

    func clear() async throws {}
}

private actor InMemoryFavoriteToggleRepository: FavoritesRepository {
    private(set) var items: [FavoriteItem] = []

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
