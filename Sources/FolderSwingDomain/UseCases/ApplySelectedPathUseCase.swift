import Foundation

public struct ApplySelectedPathUseCase: Sendable {
    private let pathTransferService: any PathTransferServing
    private let recordRecentUseCase: RecordRecentUseCase

    public init(
        pathTransferService: any PathTransferServing,
        recordRecentUseCase: RecordRecentUseCase
    ) {
        self.pathTransferService = pathTransferService
        self.recordRecentUseCase = recordRecentUseCase
    }

    public func execute(item: OverlayItem, dialog: DialogContext) async throws {
        let url = URL(fileURLWithPath: item.path)
        try await pathTransferService.applyDirectory(url, to: dialog)
        try await recordRecentUseCase.execute(
            path: item.path,
            title: item.title,
            sourceType: sourceType(for: item.kind)
        )
    }

    private func sourceType(for kind: OverlayItemKind) -> RecentSourceType {
        switch kind {
        case .finderContext:
            return .finderContext
        case .favorite:
            return .favorite
        case .recent:
            return .manual
        }
    }
}
