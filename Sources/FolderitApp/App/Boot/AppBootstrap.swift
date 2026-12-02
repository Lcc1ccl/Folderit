import AppKit
import FolderitDomain
import FolderitServices
import ServiceManagement

@MainActor
final class AppBootstrap {
    private let logger = Log()
    private let permissionManager = PermissionManager()
    private let finder = FinderContextService(provider: AppleScriptFinderContextProvider())
    private lazy var finderFocus = FinderFocusMonitor(service: finder)
    private let spotlight = SpotlightFileSearch()
    private let transfer = PathTransferService()
    private let overlay = SearchOverlayController()
    private let menu = MenuBarController()
    private let snapshots = SystemWindowSnapshotProvider()
    private lazy var detector = DialogDetector(frontAppMonitor: FrontAppMonitor(),
        snapshotProvider: snapshots, inspector: AXDialogInspector(), logger: logger)
    private var permissionState: PermissionState = .bothMissing
    private let preferences = AppPreferences()
    private lazy var settings = SettingsWindowController()
    private var pendingRequest: PermissionKind?
    private var trial: Process?
    private var loginItemMessage: String?
    private var inputMonitor: Any?
    private var permissionWatch: Task<Void, Never>?
    private var detecting = false
    private var live = false
    private var permissionRevision = 0
    private lazy var session = makeSession()

    private func makeSession() -> DialogSearchSession {
        DialogSearchSession(
        finderLookup: { [weak self] in
            guard let self, permissionState.automationGranted else { return [] }
            return try await finder.readOpenDirectories().map { URL(fileURLWithPath: $0.path, isDirectory: true) }
        },
        search: { [spotlight] query, dialog in
            try await spotlight.search(query: query, directoriesOnly: dialog.kind == .chooseDirectory,
                                       allowedFileExtensions: dialog.allowedFileExtensions)
        },
        navigate: { [transfer, logger] url, dialog in
            let start = ContinuousClock.now
            do {
                try await transfer.navigate(to: url, in: dialog)
                await logger.record(.info, "navigation_verified", metadata: [
                    "kind": dialog.kind.rawValue, "bundleID": dialog.appBundleID,
                    "duration": String(describing: start.duration(to: .now))])
            } catch {
                if !Task.isCancelled {
                    await logger.record(.warning, "navigation_failed", metadata: ["reason": error.localizedDescription])
                }
                throw error
            }
        },
        pinned: preferences.pinnedDirectories, recentLookup: FilePanelRecentDirectories.load
        )
    }

    func start() {
        configureSettings()
        menu.onOpenSettings = { [weak self] in self?.openSettings() }
        menu.onOpenGuide = { [weak self] in self?.settings.showOnboarding() }
        menu.installMenu()
        session.setAutomaticNavigationEnabled(preferences.automaticallyNavigate)
        overlay.onExpand = { [weak self] in self?.session.expand() }
        overlay.onCollapse = { [weak self] in self?.session.collapse() }
        overlay.onQueryChanged = { [weak self] in self?.session.changeQuery($0) }
        overlay.onSelect = { [weak self] in self?.session.select($0) }
        overlay.onTogglePin = { [weak self] in self?.session.togglePin($0) }
        session.onPinnedChanged = { [preferences] in preferences.pinnedDirectories = $0 }
        overlay.onRetry = { [weak self] in self?.session.retrySearch() }
        session.onUpdate = { [weak self] results, status in
            self?.overlay.update(results: results, status: status)
        }
        session.onApplied = { [weak self] in
            self?.overlay.collapse()
        }
        detector.isApplyingPath = { [weak self] in self?.session.isApplyingPath == true }
        detector.onDialogChanged = { [weak self] in self?.handleDialogChange($0) }

        #if DEBUG
        if AppRuntimeIdentity.shouldPreviewOverlay(environment: ProcessInfo.processInfo.environment) {
            let frame = NSScreen.main?.visibleFrame ?? .zero
            overlay.show(dialog: DialogContext(id: "preview", ownerPID: getpid(), windowID: 0,
                frame: CGRect(x: frame.midX - 240, y: frame.midY - 80, width: 480, height: 180),
                kind: .openPanel, appBundleID: "preview"))
            return
        }
        #endif

        live = true
        permissionWatch = Task {
            await refreshPermissions()
            guard !Task.isCancelled else { return }
            if !preferences.dismissedWelcome { settings.showOnboarding() }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
                await refreshPermissions()
            }
        }
    }

    func stop() {
        live = false
        permissionWatch?.cancel()
        if let trial, trial.isRunning { trial.terminate() }
        finderFocus.update(enabled: false)
        stopDetection()
    }

    private func stopDetection() {
        detector.stop()
        detecting = false
        handleDialogChange(nil)
    }

    private func refreshPermissions() async {
        guard live else { return }
        permissionRevision += 1
        let revision = permissionRevision
        let next = await permissionManager.refreshStatus()
        guard live, revision == permissionRevision, !Task.isCancelled else { return }
        let previous = permissionState
        permissionState = next
        updatePresentation()
        finderFocus.update(enabled: next == .allGranted)
        if permissionState.accessibilityGranted && !detecting {
            detecting = true
            detector.start()
        } else if !permissionState.accessibilityGranted && detecting {
            stopDetection()
        }
        if previous != next {
            await logger.record(.info, "permission_state", metadata: ["state": next.rawValue])
        }
    }

    private func handleDialogChange(_ dialog: DialogContext?) {
        if dialog?.id != session.dialog?.id {
            overlay.hide()
            let ids = (CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]])?
                .compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value } ?? []
            session.setDialog(dialog, liveWindows: Set(ids))
        } else {
            session.setDialog(dialog, liveWindows: [])
        }
        observeInteraction(whileAutomaticallyNavigating: dialog != nil && preferences.automaticallyNavigate)
        if let dialog { overlay.show(dialog: dialog) }
        else { overlay.hide() }
    }

    private func observeInteraction(whileAutomaticallyNavigating enabled: Bool) {
        if !enabled {
            if let inputMonitor { NSEvent.removeMonitor(inputMonitor) }
            inputMonitor = nil
            return
        }
        guard inputMonitor == nil else { return }
        // The monitor exists only while a file panel is present and following is
        // enabled. It records no keystrokes. Any user input cancels the automatic jump.
        inputMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]
        ) { [weak self] event in
            guard let cg = event.cgEvent,
                  cg.getIntegerValueField(.eventSourceUserData) != PathTransferService.eventTag,
                  cg.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else { return }
            MainActor.assumeIsolated { self?.session.userDidInteract() }
        }
    }

    func openSettings() {
        // An explicit visit to Settings also dismisses the first-launch guide.
        preferences.dismissedWelcome = true
        settings.showSettings()
        refreshWhenActive()
    }

    func refreshWhenActive() {
        Task { await refreshPermissions() }
    }

    private func configureSettings() {
        settings.onOpenSettings = { [weak self] in self?.openSettings() }
        settings.onRequestPermission = { [weak self] in self?.request($0) ?? false }
        settings.onOpenSystemSettings = { [weak self] in self?.openPrivacySettings($0) }
        settings.onRefresh = { [weak self] in self?.refreshWhenActive() }
        settings.onSetAutomaticNavigation = { [weak self] enabled in
            guard let self else { return }
            preferences.automaticallyNavigate = enabled
            session.setAutomaticNavigationEnabled(enabled)
            observeInteraction(whileAutomaticallyNavigating: enabled && session.dialog != nil)
            updatePresentation()
        }
        settings.onFinishOnboarding = { [weak self] in self?.preferences.dismissedWelcome = true }
        settings.onTryPanel = { [weak self] in self?.startTrial() }
        settings.onRevealApp = { AppRuntimeIdentity.revealStableAppBundleInFinder() }
        settings.onSetLoginItem = { [weak self] enabled in self?.setLoginItem(enabled) }
        settings.onOpenLoginItems = { SMAppService.openSystemSettingsLoginItems() }
    }

    private func updatePresentation() {
        let automatic = preferences.automaticallyNavigate
        menu.update(permission: permissionState, automaticNavigation: automatic)
        settings.update(permission: permissionState, automaticNavigation: automatic)
        let registration = SMAppService.mainApp.status
        let awaitingApproval = registration == .requiresApproval
        settings.updateLoginItem(enabled: registration == .enabled || awaitingApproval,
                                 requiresApproval: awaitingApproval, message: loginItemMessage)
    }

    private func setLoginItem(_ enabled: Bool) {
        loginItemMessage = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginItemMessage = "无法更改登录项。\(error.localizedDescription)"
        }
        updatePresentation()
    }

    private func request(_ kind: PermissionKind) -> Bool {
        guard pendingRequest == nil else { return false }
        pendingRequest = kind
        Task {
            defer { pendingRequest = nil }
            switch kind {
            case .accessibility: permissionManager.requestAccessibilityPrompt()
            case .automation: await permissionManager.requestAutomationPrompt()
            }
            await refreshPermissions()
        }
        return true
    }

    private func openPrivacySettings(_ kind: PermissionKind) {
        let guide = PermissionGuidanceCatalog.guidance(for: kind)
        for route in [guide.settingsURLString, PermissionGuidanceCatalog.privacySettingsURL] {
            if let url = URL(string: route), NSWorkspace.shared.open(url) { return }
        }
        presentError("无法打开系统设置", detail: guide.settingsPathDescription)
    }

    private func startTrial() {
        if let trial, trial.isRunning {
            NSRunningApplication(processIdentifier: trial.processIdentifier)?.activate(options: [])
            return
        }
        guard let executable = Bundle.main.executableURL else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = [TrialPanel.argument, String(getpid())]
        do {
            try process.run()
            trial = process
        } catch {
            presentError("无法打开试用面板", detail: error.localizedDescription)
        }
    }

    private func presentError(_ title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        if let window = settings.window { alert.beginSheetModal(for: window) }
        else { alert.runModal() }
    }
}
