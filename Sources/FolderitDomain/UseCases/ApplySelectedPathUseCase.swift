import Foundation

public struct ApplySelectedPathUseCase: Sendable {
    private let pathTransferService: any PathTransferServing

    public init(
        pathTransferService: any PathTransferServing
    ) {
        self.pathTransferService = pathTransferService
    }

    public func execute(item: OverlayItem, dialog: DialogContext) async throws -> URL {
        let url = URL(fileURLWithPath: item.path)
        try await pathTransferService.applyDirectory(url, to: dialog)
        return url
    }

    public func recentSourceType(for kind: OverlayItemKind) -> RecentSourceType {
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
