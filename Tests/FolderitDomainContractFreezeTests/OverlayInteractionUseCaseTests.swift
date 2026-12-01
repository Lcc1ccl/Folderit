import Foundation
import Testing
@testable import FolderitDomain

struct OverlayInteractionUseCaseTests {
    @Test("ApplySelectedPathUseCase returns the attempted path after transport succeeds")
    func applySelectedPathReturnsAttemptedPath() async throws {
        let transfer = RecordingPathTransferService()
        let useCase = ApplySelectedPathUseCase(pathTransferService: transfer)
        let dialog = DialogContext(
            id: "dialog-1",
            ownerPID: 123,
            windowID: 7,
            frame: .zero,
            kind: .openPanel,
            appBundleID: "com.google.Chrome"
        )
        let item = OverlayItem(
            id: "finder:/Users/example/Workspace",
            title: "Workspace",
            subtitle: "/Users/example",
            path: "/Users/example/Workspace",
            kind: .finderContext,
            isDefault: true
        )

        let attemptedURL = try await useCase.execute(item: item, dialog: dialog)

        #expect(attemptedURL.path == "/Users/example/Workspace")
        #expect(await transfer.appliedPath == "/Users/example/Workspace")
    }

    @Test("ApplySelectedPathUseCase propagates failures before verification")
    func applySelectedPathPropagatesFailure() async {
        let transfer = FailingPathTransferService()
        let useCase = ApplySelectedPathUseCase(pathTransferService: transfer)
        let dialog = DialogContext(
            id: "dialog-1",
            ownerPID: 123,
            windowID: 7,
            frame: .zero,
            kind: .openPanel,
            appBundleID: "com.google.Chrome"
        )
        let item = OverlayItem(
            id: "favorite:/Users/example/Projects",
            title: "Projects",
            subtitle: "/Users/example",
            path: "/Users/example/Projects",
            kind: .favorite,
            isDefault: false
        )

        await #expect(throws: FolderitError.self) {
            try await useCase.execute(item: item, dialog: dialog)
        }
    }

    @Test("ToggleFavoriteUseCase saves new favorite and removes existing one by path")
    func toggleFavoriteSavesAndRemoves() async throws {
        let repository = InMemoryFavoriteToggleRepository()
        let useCase = ToggleFavoriteUseCase(favoritesRepository: repository)
        let item = OverlayItem(
            id: "finder:/Users/example/Workspace",
            title: "Workspace",
            subtitle: "/Users/example",
            path: "/Users/example/Workspace",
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
        throw FolderitError.pathApplyFailed(.injectionFailed)
    }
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
