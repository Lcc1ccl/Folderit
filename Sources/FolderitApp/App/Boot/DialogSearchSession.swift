import Foundation
import FolderitDomain
import FolderitServices

/// Owns work for the visible panel. A backgrounded panel may reappear, but gets only one automatic jump.
@MainActor
final class DialogSearchSession {
    typealias FinderLookup = @MainActor () async throws -> [URL]
    typealias Search = @MainActor (String, DialogContext) async throws -> [URL]
    typealias Navigate = @MainActor (URL, DialogContext) async throws -> Void
    let finderLookup: FinderLookup
    let search: Search
    let navigate: Navigate
    private let recentLookup: @Sendable () async throws -> [URL]
    private var pinned: [URL]
    private var recent: [URL] = []
    private var recentTask: Task<Void, Never>?
    private var recentStatus: SearchOverlayStatus?
    var onPinnedChanged: ([URL]) -> Void = { _ in }
    var onUpdate: (SearchOverlayResults, SearchOverlayStatus?) -> Void = { _, _ in }
    var onApplied: () -> Void = {}
    var onAutoApplied: (URL) -> Void = { _ in }
    private(set) var dialog: DialogContext?
    private(set) var expanded = false
    private var attempted = [String: DialogWindowID]()
    private var query = ""
    private var finder: [URL] = []
    private var hits: [URL] = []
    private var searchStatus: SearchOverlayStatus?
    private var finderStatus: SearchOverlayStatus?
    private var navigationStatus: SearchOverlayStatus?
    private var lookupTask: Task<Void, Never>?
    private var navigationTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private(set) var autoPending = false
    private var automaticNavigationEnabled = true
    private var automaticNavigationRunning = false

    var isApplyingPath: Bool { automaticNavigationRunning || navigationStatus == .navigating }

    func setAutomaticNavigationEnabled(_ enabled: Bool) {
        automaticNavigationEnabled = enabled
        if !enabled { userDidInteract() }
    }

    init(finderLookup: @escaping FinderLookup, search: @escaping Search, navigate: @escaping Navigate,
         pinned: [URL] = [], recentLookup: @escaping @Sendable () async throws -> [URL] = { [] }) {
        self.finderLookup = finderLookup
        self.search = search
        self.navigate = navigate
        self.pinned = pinned
        self.recentLookup = recentLookup
    }

    func setDialog(_ next: DialogContext?, liveWindows: Set<DialogWindowID>) {
        guard next?.id != dialog?.id else {
            let filterChanged = next?.kind != dialog?.kind || next?.allowedFileExtensions != dialog?.allowedFileExtensions
            dialog = next
            if expanded && filterChanged { changeQuery(query) }
            return
        }
        lookupTask?.cancel()
        navigationTask?.cancel()
        searchTask?.cancel()
        recentTask?.cancel()
        recent = []
        recentStatus = nil
        expanded = false
        query = ""
        finder = []
        finderStatus = nil
        hits = []
        searchStatus = nil
        navigationStatus = nil
        autoPending = false
        automaticNavigationRunning = false
        dialog = next
        attempted = attempted.filter { liveWindows.contains($0.value) }
        guard let next else { return }
        let firstVisit = attempted.updateValue(next.windowID, forKey: next.id) == nil
        autoPending = firstVisit && automaticNavigationEnabled
        if autoPending { refreshFinder() }
    }

    private func refreshFinder() {
        lookupTask?.cancel()
        lookupTask = Task {
            repeat {
                do {
                    let urls = try await finderLookup()
                    try Task.checkCancellation()
                    finderStatus = nil
                    finder = urls
                } catch {
                    guard !Task.isCancelled else { return }
                    finder = []
                    finderStatus = .finderUnavailable
                }
                guard !Task.isCancelled, let dialog else { return }
                publish()
                if autoPending {
                    autoPending = false
                    if let url = finder.first {
                        apply(url, dialog: dialog, automatic: true)
                    }
                }
                if !expanded || finderStatus != nil { return }
                do { try await Task.sleep(for: .milliseconds(750)) } catch { return }
            } while !Task.isCancelled
        }
    }

    func userDidInteract() {
        autoPending = false
        if automaticNavigationRunning {
            navigationTask?.cancel()
            automaticNavigationRunning = false
        }
    }

    func expand() {
        userDidInteract()
        expanded = true
        refreshRecent()
        refreshFinder()
        publish()
    }

    func collapse() {
        userDidInteract()
        if navigationStatus == .navigating { navigationTask?.cancel() }
        expanded = false
        recentTask?.cancel()
        lookupTask?.cancel()
        searchTask?.cancel()
        query = ""
        hits = []
        searchStatus = nil
        navigationStatus = nil
        publish()
    }

    func changeQuery(_ value: String) {
        searchTask?.cancel()
        if navigationStatus == .navigating { navigationTask?.cancel() }
        navigationStatus = nil
        query = value
        hits = []
        guard let dialog, expanded, !value.isEmpty else {
            searchStatus = nil
            publish()
            return
        }
        searchStatus = .searching
        publish()
        searchTask = Task {
            do {
                let results = try await search(value, dialog)
                try Task.checkCancellation()
                hits = results
                searchStatus = nil
            } catch {
                guard !Task.isCancelled else { return }
                searchStatus = .searchFailed(error.localizedDescription)
            }
            publish()
        }
    }

    func retrySearch() {
        guard expanded else { return }
        if case .searchFailed = searchStatus {
            changeQuery(query)
        } else if query.isEmpty && finderStatus == .finderUnavailable {
            refreshFinder()
        } else if query.isEmpty && recentStatus != nil {
            refreshRecent()
        }
    }

    private func refreshRecent() {
        recentTask?.cancel()
        recentTask = Task {
            do {
                let directories = try await recentLookup()
                try Task.checkCancellation()
                recent = directories
                recentStatus = nil
            } catch {
                guard !Task.isCancelled else { return }
                recent = []
                recentStatus = .recentsUnavailable(error.localizedDescription)
            }
            publish()
        }
    }

    func togglePin(_ url: URL) {
        guard expanded, dialog != nil, url.isFileURL, url.hasDirectoryPath else { return }
        let path = url.standardizedFileURL.path
        if pinned.contains(where: { $0.standardizedFileURL.path == path }) {
            pinned.removeAll { $0.standardizedFileURL.path == path }
        } else {
            pinned.append(URL(fileURLWithPath: path, isDirectory: true))
        }
        onPinnedChanged(pinned)
        publish()
    }

    func select(_ url: URL) {
        userDidInteract()
        guard let dialog else { return }
        apply(url, dialog: dialog, automatic: false)
    }

    private func apply(_ url: URL, dialog: DialogContext, automatic: Bool) {
        let previous = navigationTask
        previous?.cancel()
        automaticNavigationRunning = automatic
        navigationStatus = automatic ? nil : .navigating
        publish()
        navigationTask = Task {
            // Let cancellation close the preceding Go to Folder sheet before opening another.
            await previous?.value
            do {
                try Task.checkCancellation()
                try await navigate(url, dialog)
                try Task.checkCancellation()
                automaticNavigationRunning = false
                navigationStatus = nil
                if automatic { onAutoApplied(url) }
                else { onApplied() }
            } catch {
                guard !Task.isCancelled else { return }
                automaticNavigationRunning = false
                navigationStatus = .navigationFailed(error.localizedDescription)
            }
            publish()
        }
    }

    private func publish() {
        let results = SearchOverlayResults(query: query, pinned: pinned, finder: finder, recent: recent, hits: hits)
        let empty = expanded && results.firstMatch == nil
        let emptyStatus: SearchOverlayStatus = query.isEmpty ? .prompt : .noResults
        let status = navigationStatus ?? searchStatus ?? (expanded && query.isEmpty ? finderStatus ?? recentStatus : nil)
        onUpdate(results, status ?? (empty ? emptyStatus : nil))
    }
}
