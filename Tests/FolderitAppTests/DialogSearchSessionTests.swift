import Foundation
import Testing
import FolderitDomain
import FolderitServices
@testable import FolderitApp

@MainActor
struct DialogSearchSessionTests {
    private let source = URL(fileURLWithPath: "/Alpha", isDirectory: true)
    private let other = URL(fileURLWithPath: "/Bravo", isDirectory: true)

    private func panel(_ id: String = "A") -> DialogContext {
        DialogContext(id: id, ownerPID: 42, windowID: 12, frame: .zero, kind: .openPanel, appBundleID: "host")
    }

    private func waitFor(_ event: String, _ observed: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !observed(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        try #require(observed(), "Timed out waiting for \(event)")
    }

    @Test func foregroundReturnDoesNotRepeatAutomaticNavigation() async throws {
        var jumps: [URL] = []
        let session = DialogSearchSession(finderLookup: { [source] in [source] }, search: { _, _ in [] },
                                         navigate: { url, _ in jumps.append(url) })
        session.setDialog(panel(), liveWindows: [12])
        try await waitFor("initial navigation") { !jumps.isEmpty }
        session.setDialog(nil, liveWindows: [12])
        session.setDialog(panel(), liveWindows: [12])
        #expect(!session.autoPending)
        #expect(jumps == [source])
        session.setDialog(nil, liveWindows: [])
        session.setDialog(panel("reopened"), liveWindows: [12])
        try await waitFor("reopened dialog navigation") { jumps.count >= 2 }
        #expect(jumps == [source, source])
    }

    @Test func pinPersistsAcrossSessionsWithoutNavigatingOrChangingTheQuery() async throws {
        let name = "Folderit.PinTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        let file = other.appendingPathComponent("draft.pdf", isDirectory: false)
        var navigations: [URL] = []
        func makeSession() -> DialogSearchSession {
            let session = DialogSearchSession(finderLookup: { [] }, search: { [other] _, _ in [other, file] },
                navigate: { url, _ in navigations.append(url) }, pinned: preferences.pinnedDirectories,
                recentLookup: { [source] in [source] })
            session.onPinnedChanged = { preferences.pinnedDirectories = $0 }
            return session
        }
        let first = makeSession()
        var latest: SearchOverlayResults?
        first.onUpdate = { results, _ in latest = results }
        first.setDialog(panel(), liveWindows: [12])
        first.expand()
        try await waitFor("recent directories") { latest?.bottom == [source] }
        first.changeQuery("bravo")
        try await waitFor("search hits") { latest?.bottom == [other, file] }
        first.togglePin(other)
        first.togglePin(file)
        #expect(latest?.pinned == [other])
        #expect(latest?.bottom == [file])
        #expect(latest?.query == "bravo")
        #expect(first.expanded)
        first.setDialog(nil, liveWindows: [])
        let reopened = makeSession()
        reopened.onUpdate = { results, _ in latest = results }
        reopened.setDialog(panel("new"), liveWindows: [12])
        reopened.expand()
        try await waitFor("reopened pin and history") { latest?.pinned == [other] && latest?.bottom == [source] }
        reopened.togglePin(other)
        #expect(preferences.pinnedDirectories.isEmpty)
        #expect(navigations.isEmpty)
        reopened.setDialog(nil, liveWindows: [])
    }

    @Test func manualSelectionWinsDuringFinderLookup() async throws {
        var jumps: [URL] = []
        var finishLookup: CheckedContinuation<Void, Never>?
        let session = DialogSearchSession(finderLookup: { [source] in
            await withCheckedContinuation { finishLookup = $0 }
            return [source]
        }, search: { _, _ in [] }, navigate: { url, _ in jumps.append(url) })
        session.setDialog(panel(), liveWindows: [12])
        try await waitFor("pending Finder snapshot") { finishLookup != nil }
        session.select(other)
        #expect(!session.autoPending)
        finishLookup?.resume()
        try await waitFor("manual navigation") { !jumps.isEmpty }
        #expect(jumps == [other])
    }

    @Test func lateQueriesAndClearingCannotReplaceCurrentResults() async throws {
        var finishOld: CheckedContinuation<Void, Never>?
        var oldReturns = 0
        let session = DialogSearchSession(finderLookup: { [source] in [source] },
            search: { [source, other] value, _ in
                if value == "old" {
                    await withCheckedContinuation { finishOld = $0 }
                    oldReturns += 1
                }
                return value == "old" ? [] : [source, other]
            }, navigate: { _, _ in })
        var groups = [[URL]]()
        session.onUpdate = { results, _ in groups = [results.finder, results.bottom] }
        session.setDialog(panel(), liveWindows: [12])
        session.expand()
        session.changeQuery("old")
        try await waitFor("first search in flight") { finishOld != nil }
        session.changeQuery("ALP")
        try await waitFor("new query results") { groups == [[source], [other]] }
        finishOld?.resume()
        finishOld = nil
        try await waitFor("late search return") { oldReturns == 1 }
        #expect(groups == [[source], [other]])
        session.changeQuery("old")
        try await waitFor("second search in flight") { finishOld != nil }
        session.changeQuery("")
        finishOld?.resume()
        try await waitFor("cleared search return") { oldReturns == 2 }
        #expect(groups == [[source], []])
        session.setDialog(nil, liveWindows: [])
    }

    @Test func retryKeepsQueryAndPinnedFinderMatches() async throws {
        struct Unavailable: LocalizedError {
            var errorDescription: String? { "Spotlight 暂不可用" }
        }
        var calls: [String] = []
        let session = DialogSearchSession(finderLookup: { [source] in [source] }, search: { [other] query, _ in
            calls.append(query)
            if calls.count == 1 { throw Unavailable() }
            return [other]
        }, navigate: { _, _ in })
        var published: [([URL], [URL], SearchOverlayStatus?)] = []
        session.onUpdate = { published.append(($0.finder, $0.bottom, $1)) }
        session.setDialog(panel(), liveWindows: [12])
        session.expand()
        session.changeQuery("alp")
        try await waitFor("search failure") {
            published.last?.0 == [source] && published.last?.2 == .searchFailed("Spotlight 暂不可用")
        }
        #expect(published.last?.0 == [source])
        #expect(published.last?.2 == .searchFailed("Spotlight 暂不可用"))
        session.retrySearch()
        try await waitFor("retried results") { published.last?.1 == [other] }
        #expect(calls == ["alp", "alp"])
        #expect(published.last?.0 == [source])
        #expect(published.last?.1 == [other])
        #expect(published.last?.2 == nil)
        session.setDialog(nil, liveWindows: [])
    }

    @Test func disabledAutoNavigationAllowsSearchWithoutCatchingUpOnEnable() async throws {
        var jumps: [URL] = []
        let session = DialogSearchSession(finderLookup: { [source] in [source] }, search: { _, _ in [] },
                                         navigate: { url, _ in jumps.append(url) })
        session.setAutomaticNavigationEnabled(false)
        session.setDialog(panel(), liveWindows: [12])
        session.setAutomaticNavigationEnabled(true)
        #expect(!session.autoPending)
        session.expand()
        #expect(jumps.isEmpty)
        session.select(other)
        try await waitFor("manual navigation with automatic mode off at launch") { !jumps.isEmpty }
        #expect(jumps == [other])
        session.setDialog(nil, liveWindows: [12])
        session.setDialog(panel(), liveWindows: [12])
        #expect(!session.autoPending)
        #expect(jumps == [other])
        session.setDialog(panel("new"), liveWindows: [12])
        try await waitFor("new dialog automatic navigation") { jumps.count >= 2 }
        #expect(jumps == [other, source])
        session.setDialog(nil, liveWindows: [])
    }

    @Test func disablingAutoNavigationCancelsTransferInProgress() async throws {
        var finishTransfer: CheckedContinuation<Void, Never>?
        var cancelled = false
        var completed = false
        let session = DialogSearchSession(finderLookup: { [source] in [source] }, search: { _, _ in [] },
                                         navigate: { _, _ in
            await withCheckedContinuation { finishTransfer = $0 }
            cancelled = Task.isCancelled
            try Task.checkCancellation()
            completed = true
        })
        session.setDialog(panel(), liveWindows: [12])
        try await waitFor("transfer in progress") { finishTransfer != nil }
        session.setAutomaticNavigationEnabled(false)
        finishTransfer?.resume()
        try await waitFor("transfer cancellation") { cancelled || completed }
        #expect(cancelled)
        #expect(!completed)
        session.setDialog(nil, liveWindows: [])
    }

    @Test func dismissingTheListCancelsAnUnfinishedManualTransfer() async throws {
        var finish: CheckedContinuation<Void, Never>?
        var cancelled = false
        var applied = false
        let session = DialogSearchSession(finderLookup: { [] }, search: { _, _ in [] }, navigate: { _, _ in
            await withCheckedContinuation { finish = $0 }
            cancelled = Task.isCancelled
            try Task.checkCancellation()
        })
        session.onApplied = { applied = true }
        session.setDialog(panel(), liveWindows: [12])
        session.expand()
        session.select(other)
        try await waitFor("manual transfer in progress") { finish != nil }
        session.collapse()
        finish?.resume()
        try await waitFor("dismissal cancellation") { cancelled || applied }
        #expect(cancelled)
        #expect(!applied)
        session.setDialog(nil, liveWindows: [])
    }

    @Test func automaticNavigationPublishesEchoCallbackSeparatelyFromManualApply() async throws {
        var autoApplied: [URL] = []
        var manualApplied = 0
        let session = DialogSearchSession(
            finderLookup: { [source] in [source] },
            search: { _, _ in [] },
            navigate: { _, _ in }
        )
        session.onAutoApplied = { autoApplied.append($0) }
        session.onApplied = { manualApplied += 1 }

        session.setDialog(panel(), liveWindows: [12])
        try await waitFor("auto apply echo callback") { autoApplied == [source] }
        #expect(manualApplied == 0)

        session.expand()
        session.select(other)
        try await waitFor("manual apply callback") { manualApplied == 1 }
        #expect(autoApplied == [source])
        session.setDialog(nil, liveWindows: [])
    }
}
