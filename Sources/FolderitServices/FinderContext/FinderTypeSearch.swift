import AppKit
import ApplicationServices
import FolderitDomain

/// Finder keeps its original keyboard handling until the window, folder and native
/// editor are all ready. The attached file-dialog search has its own controller.
@MainActor
public final class FinderTypeSearch {
    public var onInputProblem: ((String?) -> Void)?

    private lazy var overlay: SearchOverlayController = {
        let panel = SearchOverlayController()
        panel.onCollapse = { [weak self] in self?.close() }
        panel.onQueryChanged = { [weak self] in self?.search($0) }
        panel.onPreview = { [weak self] in self?.preview($0) }
        panel.onSelect = { [weak self] in self?.select($0) }
        return panel
    }()
    private let automation = FinderSearchAutomation()
    private let spotlight = SpotlightFileSearch()
    private var highlight: NSPanel?
    private var poll: Task<Void, Never>?
    private var contextTask: Task<Void, Never>?
    private var activationObserver: NSObjectProtocol?
    private var contextDue = ContinuousClock.now
    private var observedWindow: FinderBrowserWindow?
    private var readyLocation: FinderSearchLocation?
    private var session: Session?
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var finderPID: pid_t?
    private var inputProblem: String? {
        didSet {
            if inputProblem != oldValue { onInputProblem?(inputProblem.map { FolderitLanguage.current.text($0) }) }
        }
    }

    @MainActor private final class Session {
        var window: FinderBrowserWindow
        var location: FinderSearchLocation
        var index: FinderDirectoryIndex
        var query = ""
        var local: [URL] = []
        var other: [URL] = []
        var loadingLocal = false
        var loadingOther = false
        var localError: String?
        var spotlightError: String?
        var actionError: String?
        var localTask: Task<Void, Never>?
        var spotlightTask: Task<Void, Never>?
        var previewTask: Task<Void, Never>?
        var selectionTask: Task<Void, Never>?

        init(window: FinderBrowserWindow, location: FinderSearchLocation) {
            self.window = window
            self.location = location
            index = FinderDirectoryIndex(directory: location.directory)
        }
    }

    public init() {}

    package func updateLanguage(_ language: FolderitLanguage) {
        overlay.updateLanguage(language)
        onInputProblem?(inputProblem.map { language.text($0) })
    }

    package func updateAppearance(glassTransparency: Double) {
        overlay.applyStylePreferences(glassTransparency: glassTransparency, showsShortcutHint: false)
    }

    public func update(enabled: Bool) {
        if enabled, poll == nil {
            _ = overlay
            activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            poll = Task { [weak self] in
                while !Task.isCancelled {
                    guard let self else { return }
                    refresh()
                    do { try await Task.sleep(for: .milliseconds(160)) } catch { return }
                }
            }
        } else if !enabled, poll != nil {
            poll?.cancel()
            poll = nil
            if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
            activationObserver = nil
            disconnectFinder()
            inputProblem = nil
        }
    }

    private func disconnectFinder() {
        close()
        contextTask?.cancel()
        contextTask = nil
        observedWindow = nil
        readyLocation = nil
        contextDue = .now
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tapSource = nil
        tap = nil
        finderPID = nil
    }

    private func refresh() {
        guard AXIsProcessTrusted(), let finder = NSWorkspace.shared.frontmostApplication,
              finder.bundleIdentifier == "com.apple.finder" else {
            if finderPID != nil { disconnectFinder() }
            return
        }
        let pid = finder.processIdentifier
        if finderPID != pid || tap.map({ !CGEvent.tapIsEnabled(tap: $0) }) == true { disconnectFinder() }
        finderPID = pid
        if tap == nil, !connectTap(pid: pid) { return }
        guard let current = FinderBrowserWindow.read(pid: pid, readFocus: session == nil) else {
            close()
            observedWindow = nil
            readyLocation = nil
            return
        }

        if let session {
            guard session.window.sameTab(as: current),
                  session.selectionTask != nil || session.window.sameFolderView(as: current) else {
                close()
                readyLocation = nil
                contextDue = .now
                return
            }
            if session.window.frame != current.frame {
                if !overlay.moveFinderSearch(to: ScreenCoordinateNormalizer.appKitFrame(fromTopLeftFrame: current.frame)) {
                    close()
                    return
                }
                cancelPreview(in: session)
            }
            if session.selectionTask == nil { session.window = current }
        }

        if observedWindow?.sameFolderView(as: current) != true {
            readyLocation = nil
            contextDue = .now
        }
        observedWindow = current
        // A tab or title change invalidates readiness immediately. The slower
        // window-ID/URL check also catches navigation between identically named folders.
        guard session?.selectionTask == nil, contextTask == nil, ContinuousClock.now >= contextDue,
              session != nil || current.fileFocus != nil else { return }
        contextDue = .now + .milliseconds(650)
        contextTask = Task { [weak self, automation] in
            defer { if !Task.isCancelled { self?.contextTask = nil } }
            do {
                let location = try await automation.location()
                guard !Task.isCancelled, let self,
                      observedWindow?.sameFolderView(as: current) == true else { return }
                readyLocation = location
                if let session, session.selectionTask == nil, session.location != location { close() }
            } catch {
                guard !Task.isCancelled, let self else { return }
                readyLocation = nil
                close()
            }
        }
    }

    private func connectTap(pid: pid_t) -> Bool {
        let types: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]
        let mask = types.reduce(CGEventMask(0)) { $0 | (CGEventMask(1) << $1.rawValue) }
        let reference = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreateForPid(pid: pid, place: .headInsertEventTap, options: .defaultTap,
                                              eventsOfInterest: mask, callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let search = Unmanaged<FinderTypeSearch>.fromOpaque(context).takeUnretainedValue()
            let consumed = MainActor.assumeIsolated { search.handle(type: type, event: event) }
            return consumed ? nil : Unmanaged.passUnretained(event)
        }, userInfo: reference), let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else {
            inputProblem = CGPreflightListenEventAccess()
                ? "finder.inputUnavailable"
                : "finder.inputPermission"
            return false
        }
        self.tap = tap
        tapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        inputProblem = nil
        return true
    }

    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        guard type == .keyDown else {
            close()
            return false
        }
        guard let pid = finderPID, AXIsProcessTrusted(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              event.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()),
              let key = NSEvent(cgEvent: event) else { return false }

        // Keys already queued for Finder also go through the same field editor.
        if let session {
            guard !event.flags.contains(.maskCommand), !event.flags.contains(.maskControl),
                  session.window.stillFrontmost() else {
                close()
                return false
            }
            return overlay.forwardFinderKey(key)
        }
        guard Self.startsSearch(key), let window = observedWindow, let location = readyLocation,
              window.stillFocusedForTyping() else { return false }
        session = Session(window: window, location: location)
        let frame = ScreenCoordinateNormalizer.appKitFrame(fromTopLeftFrame: window.frame)
        let accepted = overlay.beginFinderSearch(frame: frame, firstKey: key)
        if !accepted { close() }
        return accepted
    }

    static func startsSearch(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, !event.isARepeat,
              event.modifierFlags.intersection([.command, .control, .option, .function]).isEmpty,
              let text = event.characters, !text.isEmpty else { return false }
        return text.unicodeScalars.allSatisfy {
            !CharacterSet.whitespacesAndNewlines.contains($0) && !CharacterSet.controlCharacters.contains($0)
                && $0.properties.generalCategory != .privateUse
        }
    }

    private func isCurrent(_ session: Session, allowsDirectoryChange: Bool = false) -> Bool {
        guard self.session === session, let current = FinderBrowserWindow.read(pid: session.window.pid) else { return false }
        return allowsDirectoryChange ? session.window.sameTab(as: current) : session.window.sameFolderView(as: current)
    }

    private func close() {
        guard let session else { return }
        self.session = nil
        session.selectionTask?.cancel()
        session.spotlightTask?.cancel()
        session.localTask?.cancel()
        cancelPreview(in: session)
        overlay.hide()
    }

    private func search(_ query: String) {
        guard let session, session.query != query else { return }
        session.query = query
        session.actionError = nil
        session.localTask?.cancel()
        session.spotlightTask?.cancel()
        cancelPreview(in: session)
        // Native editing runs inside the event tap for the first key. Lookups and
        // their AX validation must wait until the original event has been returned.
        Task { [weak self, weak session] in
            guard let self, let session, session.query == query, self.session === session else { return }
            search(in: session)
        }
    }

    private func search(in session: Session) {
        session.localTask?.cancel()
        session.spotlightTask?.cancel()
        cancelPreview(in: session)
        session.local = []
        session.other = []
        session.localError = nil
        session.spotlightError = nil
        let query = session.query
        session.loadingLocal = !query.isEmpty
        session.loadingOther = !query.isEmpty
        publish(session)
        guard !query.isEmpty else { return }

        session.localTask = Task { [weak self, weak session] in
            while let session, !Task.isCancelled {
                let wasLoading = session.loadingLocal
                let previous = session.local
                let previousError = session.localError
                do {
                    let matches = try await session.index.matches(query)
                    try Task.checkCancellation()
                    session.local = matches
                    session.localError = nil
                } catch {
                    guard !Task.isCancelled else { return }
                    session.local = []
                    session.localError = FolderitLanguage.current.text("finder.localError", error.localizedDescription)
                }
                session.loadingLocal = false
                if wasLoading || previous != session.local || previousError != session.localError {
                    self?.publish(session)
                }
                do { try await Task.sleep(for: .milliseconds(700)) } catch { return }
            }
        }
        session.spotlightTask = Task { [weak self, weak session, spotlight] in
            guard let session else { return }
            do {
                let matches = try await spotlight.search(query: query)
                try Task.checkCancellation()
                session.other = matches.filter { !session.location.contains($0) }
            } catch {
                guard !Task.isCancelled else { return }
                session.spotlightError = FolderitLanguage.current.text("finder.otherError", error.localizedDescription)
            }
            session.loadingOther = false
            self?.publish(session)
        }
    }

    private func publish(_ session: Session) {
        guard isCurrent(session, allowsDirectoryChange: session.selectionTask != nil) else {
            if self.session === session { close() }
            return
        }
        let results = SearchOverlayResults(query: session.query, currentDirectory: session.local, otherLocations: session.other)
        let status: SearchOverlayStatus?
        if session.selectionTask != nil { status = .navigating }
        else if let reason = session.actionError { status = .navigationFailed(reason) }
        else if let reason = session.localError ?? session.spotlightError { status = .finderSearchStatus(reason) }
        else if session.loadingLocal || session.loadingOther { status = .searching }
        else if !session.query.isEmpty, results.firstMatch == nil { status = .noResults }
        else { status = nil }
        overlay.update(results: results, status: status)
    }

    private func cancelPreview(in session: Session) {
        session.previewTask?.cancel()
        session.previewTask = nil
        highlight?.orderOut(nil)
    }

    private func preview(_ url: URL?) {
        guard let session else { return }
        cancelPreview(in: session)
        guard let url, session.selectionTask == nil, session.location.contains(url) else { return }
        session.previewTask = Task { [weak self, weak session, automation] in
            do {
                try await Task.sleep(for: .milliseconds(115))
                guard let self, let session, isCurrent(session) else { return }
                let location = try await automation.location()
                try Task.checkCancellation()
                guard isCurrent(session) else { return }
                guard location == session.location else {
                    close()
                    return
                }
                let frame = try await scroll(to: url, in: session.window)
                try Task.checkCancellation()
                guard isCurrent(session) else { return }
                let marker = highlight ?? makeHighlight()
                highlight = marker
                marker.setFrame(ScreenCoordinateNormalizer.appKitFrame(fromTopLeftFrame: frame).insetBy(dx: -3, dy: -2),
                                display: true)
                marker.orderFrontRegardless()
                if session.actionError != nil {
                    session.actionError = nil
                    publish(session)
                }
            } catch {
                guard !Task.isCancelled, let self, let session, isCurrent(session) else { return }
                session.actionError = error.localizedDescription
                publish(session)
            }
        }
    }

    private func select(_ url: URL) {
        guard let session, session.selectionTask == nil, isCurrent(session) else { return }
        cancelPreview(in: session)
        session.actionError = nil
        session.selectionTask = Task { [weak self, weak session, automation] in
            guard let self, let session else { return }
            do {
                let location = try await automation.select(url, from: session.location, in: session.window)
                guard let current = FinderBrowserWindow.read(pid: session.window.pid), session.window.sameTab(as: current) else {
                    throw FinderSearchError.contextChanged
                }
                _ = try await scroll(to: url, in: current)
                let verified = try await automation.location()
                try Task.checkCancellation()
                guard verified == location, isCurrent(session, allowsDirectoryChange: true) else {
                    throw FinderSearchError.contextChanged
                }
                readyLocation = nil
                contextDue = .now
                close()
            } catch {
                guard !Task.isCancelled, isCurrent(session, allowsDirectoryChange: true) else { return }
                do {
                    guard let location = try await automation.location(), location.windowID == session.location.windowID,
                          let current = FinderBrowserWindow.read(pid: session.window.pid), session.window.sameTab(as: current) else {
                        close()
                        return
                    }
                    try Task.checkCancellation()
                    session.selectionTask = nil
                    session.actionError = error.localizedDescription
                    session.window = current
                    if location == session.location {
                        publish(session)
                    } else {
                        session.location = location
                        session.index = FinderDirectoryIndex(directory: location.directory)
                        search(in: session)
                    }
                } catch {
                    if !Task.isCancelled { close() }
                }
            }
        }
        publish(session)
    }

    private func scroll(to url: URL, in window: FinderBrowserWindow) async throws -> CGRect {
        let task = Task.detached(priority: .userInitiated) { try await window.scrollToItem(url) }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func makeHighlight() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        let outline = NSView()
        outline.wantsLayer = true
        outline.layer?.borderColor = FolderitPalette.accent.cgColor
        outline.layer?.borderWidth = 2
        outline.layer?.cornerRadius = 5
        panel.contentView = outline
        panel.setAccessibilityHidden(true)
        return panel
    }
}
