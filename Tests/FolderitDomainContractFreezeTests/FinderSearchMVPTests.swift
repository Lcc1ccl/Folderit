import Foundation
import FolderitDomain
import FolderitServices
import Testing

struct FinderSearchMVPTests {
    @Test("A recently visited inactive tab remains ahead of an older visible window")
    func recentlyFocusedTabOrder() async {
        let now = Date.now
        let provider = SnapshotFinder(items: ["front", "old", "hidden"].map {
            FinderContextItem(title: $0, path: "/\($0)", activatedAt: now, sourceWindowKey: $0)
        })
        let service = FinderContextService(provider: provider, directoryExists: { _ in true })
        for id in ["old", "hidden", "front"] {
            await service.recordFocus(windowID: id)
        }
        #expect(await service.refreshCurrentContext().map(\.title) == ["front", "hidden", "old"])
    }

    @Test("A failed refresh drops the last known Finder directory")
    func failedRefreshClearsCache() async {
        let cache = FinderContextCache(items: [FinderContextItem(title: "Closed", path: "/closed")])
        let service = FinderContextService(provider: DeniedFinder(), cache: cache)
        #expect(await service.refreshCurrentContext().isEmpty)
        #expect(await service.latestContext() == nil)
    }

    @Test("A cancelled Spotlight query does not deliver results")
    func cancelsSearch() async {
        let task = Task { try await SpotlightFileSearch().search(query: "a") }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test("Spotlight reads a real indexed source and enforces dialog filters",
          .enabled(if: ProcessInfo.processInfo.environment["FOLDERIT_LIVE_SEARCH"] == "1"))
    func realSpotlight() async throws {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("FinderAutomationAndOverlayStubTests.swift")
        let search = SpotlightFileSearch()
        let clock = ContinuousClock()
        let started = clock.now
        let files = try await search.search(query: "finderautomationandoverlaystub", allowedFileExtensions: ["Swift"])
        #expect(files.contains { $0.path == source.path })
        print("Real Spotlight search: \(started.duration(to: clock.now))")
        let dirs = try await search.search(query: "finderautomationandoverlaystub", directoriesOnly: true)
        #expect(dirs.isEmpty)
        let wrongType = try await search.search(query: "finderautomationandoverlaystub", allowedFileExtensions: ["png"])
        #expect(wrongType.isEmpty)
        let project = source.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let projectMatches = try await search.search(query: project.lastPathComponent, directoriesOnly: true)
        #expect(projectMatches.contains { $0.path == project.path })
    }
}

private struct DeniedFinder: FinderContextProviding {
    func fetchCurrentContext() async throws -> [FinderContextItem] {
        throw FinderAppleScriptError.executionFailed("Finder access denied")
    }
}

private struct SnapshotFinder: FinderContextProviding {
    let items: [FinderContextItem]
    func fetchCurrentContext() async throws -> [FinderContextItem] { items }
}
