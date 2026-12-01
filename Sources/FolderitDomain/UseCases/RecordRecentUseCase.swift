import Foundation

public struct RecordRecentUseCase: Sendable {
    private let recentsRepository: any RecentsRepository

    public init(recentsRepository: any RecentsRepository) {
        self.recentsRepository = recentsRepository
    }

    public func execute(path: String, title: String, sourceType: RecentSourceType) async throws {
        try await recentsRepository.upsert(path: path, title: title, sourceType: sourceType)
    }
}
