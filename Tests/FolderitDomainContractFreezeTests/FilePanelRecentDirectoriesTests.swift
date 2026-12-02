import Foundation
import Testing
@testable import FolderitServices

struct FilePanelRecentDirectoriesTests {
    @Test func resolvesSystemBookmarksAndLegacyPathsInOrder() throws {
        let file = URL(fileURLWithPath: #filePath)
        let folder = file.deletingLastPathComponent()
        let parent = folder.deletingLastPathComponent()
        let bookmark = try folder.bookmarkData()
        let missing = folder.appendingPathComponent(UUID().uuidString)
        let urls = try FilePanelRecentDirectories.directories(from: [bookmark, missing.path, file.path, parent.absoluteString])
        #expect(urls.map(\.path) == [folder.path, parent.path])
        #expect(urls.map(\.hasDirectoryPath) == [true, true])
        #expect(throws: CocoaError.self) { try FilePanelRecentDirectories.directories(from: [1234]) }
    }
}
