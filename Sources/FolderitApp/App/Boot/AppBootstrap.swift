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
    private let updater = SoftwareUpdateController()
    private let snapshots = SystemWindowSnapshotProvider()
    private lazy var detector = DialogDetector(frontAppMonitor: FrontAppMonitor(),
        snapshotProvider: snapshots, inspector: AXDialogInspector(), logger: logger)
    private var permissions: PermissionSnapshot?
    private let preferences = AppPreferences()
    private lazy var settings = SettingsWindowController()
    private var requestingFinder = false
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
            guard let self, permissions?.finderAutomation == .granted else { return [] }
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

    func start(launchedAtLogin: Bool) {
        configureSettings()
        menu.onOpenSettings = { [weak self] in self?.openSettings() }
        menu.onOpenGuide = { [weak self] in self?.settings.showOnboarding() }
        NSApp.appearance = preferences.appearance.appKitAppearance
        menu.installMenu(showsIcon: preferences.showsMenuBarIcon)
        updatePreferencesPresentation()
        updateLoginItemPresentation()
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

        updater.start(automatic: preferences.automaticallyCheckForUpdates)
        live = true
        if !preferences.dismissedWelcome {
            settings.showOnboarding()
        } else if !preferences.showsMenuBarIcon, !launchedAtLogin {
            openSettings()
        } else {
            restartPermissionWatch()
        }
    }

    func stop() {
        live = false
        updater.stop()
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

    private func restartPermissionWatch() {
        guard live else { return }
        permissionWatch?.cancel()
        permissionWatch = Task { [weak self] in
            while let self, !Task.isCancelled {
                await refreshPermissions()
                // Keep watching in the background because revocation stops
                // dialog detection. While users are granting permissions, check sooner.
                let delay: Duration = settings.isShowingWindow ? .milliseconds(700) : .seconds(4)
                do { try await Task.sleep(for: delay) } catch { return }
            }
        }
    }

    private func refreshPermissions() async {
        guard live, !requestingFinder else { return }
        permissionRevision += 1
        let revision = permissionRevision
        let next = await permissionManager.inspect()
        guard live, revision == permissionRevision, !Task.isCancelled else { return }
        let changed = permissions != next
        if changed {
            permissions = next
            updateMenuStatus()
        }
        settings.updatePermissions(next)
        finderFocus.update(enabled: next.state == .allGranted)
        if next.accessibilityGranted && !detecting {
            detecting = true
            detector.start()
        } else if !next.accessibilityGranted && detecting {
            stopDetection()
        }
        if changed {
            await logger.record(.info, "permission_state", metadata: ["state": next.state.rawValue])
        }
    }

    private func updateMenuStatus() {
        menu.update(permission: permissions?.state, automaticNavigation: preferences.automaticallyNavigate)
    }

    func reopen() {
        if !settings.bringBackWindow() {
            openSettings()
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
    }

    func refreshWhenActive() {
        updateLoginItemPresentation()
        Task { await refreshPermissions() }
    }

    private func configureSettings() {
        settings.updateAutomaticUpdateChecks(enabled: preferences.automaticallyCheckForUpdates)
        updater.onStateChanged = { [weak self] in self?.settings.updateSoftwareUpdate($0) }
        settings.onCheckForUpdates = { [weak self] in self?.updater.check() }
        settings.onInstallUpdate = { [weak self] in self?.updater.install() }
        settings.onUpdateCheckPreferenceChanged = { [weak self] enabled in
            guard let self else { return }
            preferences.automaticallyCheckForUpdates = enabled
            settings.updateAutomaticUpdateChecks(enabled: enabled)
            updater.setAutomatic(enabled)
        }
        settings.onOpenSettings = { [weak self] in self?.openSettings() }
        settings.onRequestPermission = { [weak self] in self?.request($0) }
        settings.onOpenSystemSettings = { [weak self] in self?.openPrivacySettings($0) }
        settings.onRefresh = { [weak self] in self?.refreshWhenActive() }
        settings.onWindowVisibilityChanged = { [weak self] in self?.restartPermissionWatch() }
        settings.onSetAutomaticNavigation = { [weak self] enabled in
            guard let self else { return }
            preferences.automaticallyNavigate = enabled
            session.setAutomaticNavigationEnabled(enabled)
            observeInteraction(whileAutomaticallyNavigating: enabled && session.dialog != nil)
            updatePreferencesPresentation()
        }
        settings.onSetSearchOverlayPosition = { [weak self] position in
            guard let self else { return }
            preferences.searchOverlayPosition = position
            updatePreferencesPresentation()
        }
        settings.onSetMenuBarIcon = { [weak self] visible in
            guard let self else { return }
            preferences.showsMenuBarIcon = visible
            menu.setIconVisible(visible)
            updatePreferencesPresentation()
        }
        settings.onSetAppearance = { [weak self] appearance in
            guard let self else { return }
            preferences.appearance = appearance
            NSApp.appearance = appearance.appKitAppearance
            updatePreferencesPresentation()
        }
        settings.onFinishOnboarding = { [weak self] in self?.preferences.dismissedWelcome = true }
        settings.onTryPanel = { [weak self] in self?.startTrial() }
        settings.onRevealApp = { AppRuntimeIdentity.revealStableAppBundleInFinder() }
        settings.onOpenFinder = { [weak self] in self?.openFinder() }
        settings.onSetLoginItem = { [weak self] enabled in self?.setLoginItem(enabled) }
        settings.onOpenLoginItems = { SMAppService.openSystemSettingsLoginItems() }
    }

    private func updatePreferencesPresentation() {
        let position = preferences.searchOverlayPosition
        overlay.position = position
        settings.updatePreferences(
            automaticNavigation: preferences.automaticallyNavigate,
            showsMenuBarIcon: preferences.showsMenuBarIcon, appearance: preferences.appearance,
            searchOverlayPosition: position
        )
        updateMenuStatus()
    }

    private func updateLoginItemPresentation() {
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
        updateLoginItemPresentation()
    }

    private func request(_ kind: PermissionKind) {
        switch kind {
        case .accessibility:
            permissionManager.requestAccessibilityPrompt()
            Task { await refreshPermissions() }
        case .automation:
            guard permissions?.finderAutomation == .needsConsent, !requestingFinder else { return }
            requestingFinder = true
            permissionRevision += 1
            settings.updateFinderRequest(inProgress: true)
            Task {
                await permissionManager.requestAutomationPrompt()
                requestingFinder = false
                await refreshPermissions()
                settings.updateFinderRequest(inProgress: false)
            }
        }
    }

    private func openFinder() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.finder"),
            NSWorkspace.shared.open(url)
        {
            return
        }
        presentError("无法打开 Finder", detail: "请从程序坞打开 Finder 后重新检查。")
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
            activateTrial(trial)
            return
        }
        guard let executable = Bundle.main.executableURL else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = [TrialPanel.argument, String(getpid())]
        do {
            try process.run()
            trial = process
            activateTrial(process)
        } catch {
            presentError("无法打开试用面板", detail: error.localizedDescription)
        }
    }

    private func activateTrial(_ process: Process) {
        Task {
            // The child joins LaunchServices after Process.run() returns. Only
            // hand over focus while this app is still the one the user is using.
            let deadline = ContinuousClock.now + .seconds(1)
            while process.isRunning, NSApp.isActive, ContinuousClock.now < deadline {
                if let application = NSRunningApplication(processIdentifier: process.processIdentifier) {
                    NSApp.yieldActivation(to: application)
                    application.activate()
                    return
                }
                do { try await Task.sleep(for: .milliseconds(30)) } catch { return }
            }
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
