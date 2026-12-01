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
    var onUpdate: ([URL], [URL], SearchOverlayStatus?) -> Void = { _, _, _ in }
    var onApplied: () -> Void = {}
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

    init(finderLookup: @escaping FinderLookup, search: @escaping Search, navigate: @escaping Navigate) {
        self.finderLookup = finderLookup
        self.search = search
        self.navigate = navigate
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
        refreshFinder()
        publish()
    }

    func collapse() {
        userDidInteract()
        if navigationStatus == .navigating { navigationTask?.cancel() }
        expanded = false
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
        }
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
                if !automatic { onApplied() }
            } catch {
                guard !Task.isCancelled else { return }
                automaticNavigationRunning = false
                navigationStatus = .navigationFailed(error.localizedDescription)
            }
            publish()
        }
    }

    private func publish() {
        let matching = finder.filter { query.isEmpty || $0.path.localizedCaseInsensitiveContains(query) }
        let pinned = Set(matching.map { $0.standardizedFileURL.path })
        let global = hits.filter { !pinned.contains($0.standardizedFileURL.path) }
        let empty = expanded && matching.isEmpty && global.isEmpty
        let emptyStatus: SearchOverlayStatus = query.isEmpty ? .prompt : .noResults
        let status = navigationStatus ?? searchStatus ?? (query.isEmpty ? finderStatus : nil)
        onUpdate(matching, global, status ?? (empty ? emptyStatus : nil))
    }
}
