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
    private lazy var finderTypeSearch = FinderTypeSearch()
    private var finderInputProblem: String?
    private let menu = MenuBarController()
    private let updater = SoftwareUpdateController()
    private let snapshots = SystemWindowSnapshotProvider()
    private lazy var detector = DialogDetector(frontAppMonitor: FrontAppMonitor(),
        snapshotProvider: snapshots, inspector: AXDialogInspector(), logger: logger)
    private var permissions: PermissionSnapshot?
    private let preferences = AppPreferences()
    private var language = FolderitLanguage.current
    private lazy var settings = SettingsWindowController()
    private var requestingFinder = false
    private var trial: Process?
    private var loginItemErrorDetail: String?
    private var inputMonitor: Any?
    private var localEventMonitor: Any?
    private var optionTapDetector = OptionTapDetector()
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
        updateLanguage()
        menu.onOpenSettings = { [weak self] in self?.openSettings() }
        menu.onOpenGuide = { [weak self] in self?.settings.showOnboarding() }
        menu.onToggleAutomaticNavigation = { [weak self] in
            guard let self else { return }
            let enabled = !preferences.automaticallyNavigate
            preferences.automaticallyNavigate = enabled
            session.setAutomaticNavigationEnabled(enabled)
            updatePreferencesPresentation()
        }
        menu.onOpenPinnedDirectory = { url in
            NSWorkspace.shared.open(url)
        }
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
        session.onPinnedChanged = { [weak self] pinned in
            guard let self else { return }
            preferences.pinnedDirectories = pinned
            updateMenuStatus()
        }
        overlay.onRetry = { [weak self] in self?.session.retrySearch() }
        session.onUpdate = { [weak self] results, status in
            self?.overlay.update(results: results, status: status)
        }
        session.onApplied = { [weak self] in
            self?.overlay.collapse()
        }
        session.onAutoApplied = { [weak self] url in
            guard let self, preferences.showsAutoNavigationEcho else { return }
            overlay.showAutoNavigationEcho(for: url)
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
        observeInteraction(for: nil)
        finderTypeSearch.update(enabled: false)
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
        updateFinderTypeSearch()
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
        menu.update(
            permission: permissions?.state,
            automaticNavigation: preferences.automaticallyNavigate,
            pinnedDirectories: preferences.pinnedDirectories
        )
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
        observeInteraction(for: dialog)
        if preferences.finderTypeSearch { updateFinderTypeSearch() }
        if let dialog { overlay.show(dialog: dialog) }
        else { overlay.hide() }
    }

    private func observeInteraction(for dialog: DialogContext?) {
        guard dialog != nil else {
            if let inputMonitor { NSEvent.removeMonitor(inputMonitor) }
            if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
            inputMonitor = nil
            localEventMonitor = nil
            optionTapDetector.reset()
            return
        }

        if inputMonitor == nil {
            // The monitor exists only while a file panel is present. It records no
            // keystrokes; it cancels automatic navigation on user activity and
            // detects clean double-taps on Option to focus or collapse Folderit.
            inputMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel]
            ) { [weak self] event in
                guard let cg = event.cgEvent,
                      cg.getIntegerValueField(.eventSourceUserData) != PathTransferService.eventTag,
                      cg.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else { return }
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if event.type == .flagsChanged {
                        if self.preferences.doubleTapOptionEnabled,
                           self.optionTapDetector.handleFlagsChanged(event.modifierFlags, timestamp: event.timestamp) {
                            self.overlay.toggleKeyboardFocus()
                        }
                    } else {
                        self.optionTapDetector.recordNonModifierEvent()
                        if self.preferences.automaticallyNavigate {
                            self.session.userDidInteract()
                        }
                    }
                }
            }
        }

        if localEventMonitor == nil {
            localEventMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.flagsChanged, .keyDown, .leftMouseDown, .rightMouseDown]
            ) { [weak self] event in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if event.type == .flagsChanged {
                        if self.preferences.doubleTapOptionEnabled,
                           self.optionTapDetector.handleFlagsChanged(event.modifierFlags, timestamp: event.timestamp) {
                            self.overlay.toggleKeyboardFocus()
                        }
                    } else {
                        self.optionTapDetector.recordNonModifierEvent()
                    }
                }
                return event
            }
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
            updatePreferencesPresentation()
        }
        settings.onSetAutoNavigationEcho = { [weak self] enabled in
            guard let self else { return }
            preferences.showsAutoNavigationEcho = enabled
            updatePreferencesPresentation()
        }
        settings.onSetDoubleTapOption = { [weak self] enabled in
            guard let self else { return }
            preferences.doubleTapOptionEnabled = enabled
            if !enabled { optionTapDetector.reset() }
            updatePreferencesPresentation()
        }
        settings.onSetSearchOverlayPosition = { [weak self] position in
            guard let self else { return }
            preferences.searchOverlayPosition = position
            updatePreferencesPresentation()
        }
        settings.onSetFinderTypeSearch = { [weak self] enabled in
            guard let self else { return }
            preferences.finderTypeSearch = enabled
            updateFinderTypeSearch()
        }
        finderTypeSearch.onInputProblem = { [weak self] problem in
            self?.finderInputProblem = problem
            self?.updateFinderSearchPresentation()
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
        settings.onSetGlassTransparency = { [weak self] transparency in
            guard let self else { return }
            preferences.glassTransparency = transparency
            updatePreferencesPresentation()
        }
        settings.onSetHorizontalPlacement = { [weak self] placement in
            guard let self else { return }
            preferences.overlayHorizontalPlacement = placement
            updatePreferencesPresentation()
        }
        settings.onSetLanguage = { [weak self] selection in
            guard let self else { return }
            preferences.language = selection
            updateLanguage()
            updateMenuStatus()
            updateFinderSearchPresentation()
        }
        settings.onFinishOnboarding = { [weak self] in self?.preferences.dismissedWelcome = true }
        settings.onTryPanel = { [weak self] in self?.startTrial() }
        settings.onRevealApp = { AppRuntimeIdentity.revealStableAppBundleInFinder() }
        settings.onOpenFinder = { [weak self] in self?.openFinder() }
        settings.onSetLoginItem = { [weak self] enabled in self?.setLoginItem(enabled) }
        settings.onOpenLoginItems = { SMAppService.openSystemSettingsLoginItems() }
    }

    private func updateLanguage() {
        let selection = preferences.language
        let resolved = selection.resolved()
        settings.updateLanguage(selection: selection, resolved: resolved)
        guard resolved != language else { return }
        language = resolved
        menu.updateLanguage(resolved)
        overlay.updateLanguage(resolved)
        finderTypeSearch.updateLanguage(resolved)
    }

    private func updatePreferencesPresentation() {
        let position = preferences.searchOverlayPosition
        overlay.position = position
        settings.updatePreferences(
            automaticNavigation: preferences.automaticallyNavigate,
            showsMenuBarIcon: preferences.showsMenuBarIcon,
            appearance: preferences.appearance,
            searchOverlayPosition: position,
            showsAutoNavigationEcho: preferences.showsAutoNavigationEcho,
            doubleTapOptionEnabled: preferences.doubleTapOptionEnabled,
            glassTransparency: preferences.glassTransparency,
            horizontalPlacement: preferences.overlayHorizontalPlacement
        )
        overlay.applyStylePreferences(
            glassTransparency: preferences.glassTransparency,
            horizontalPlacement: preferences.overlayHorizontalPlacement,
            showsShortcutHint: preferences.doubleTapOptionEnabled
        )
        finderTypeSearch.updateAppearance(glassTransparency: preferences.glassTransparency)
        updateFinderSearchPresentation()
        updateMenuStatus()
    }

    private func updateFinderTypeSearch() {
        finderTypeSearch.update(enabled: live && preferences.finderTypeSearch
            && permissions?.state == .allGranted && session.dialog == nil)
        updateFinderSearchPresentation()
    }

    private func updateFinderSearchPresentation() {
        let enabled = preferences.finderTypeSearch
        let problem: String? = if enabled, let permissions, permissions.state != .allGranted {
            language.text("settings.finderTypePermissions")
        } else {
            finderInputProblem
        }
        settings.updateFinderTypeSearch(enabled: enabled, problem: problem)
    }

    private func updateLoginItemPresentation() {
        let registration = SMAppService.mainApp.status
        let awaitingApproval = registration == .requiresApproval
        settings.updateLoginItem(enabled: registration == .enabled || awaitingApproval,
                                 requiresApproval: awaitingApproval, errorDetail: loginItemErrorDetail)
    }

    private func setLoginItem(_ enabled: Bool) {
        loginItemErrorDetail = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginItemErrorDetail = error.localizedDescription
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
        presentError(language.text("settings.openFinderFailed"), detail: language.text("settings.openFinderHelp"))
    }

    private func openPrivacySettings(_ kind: PermissionKind) {
        let guide = PermissionGuidanceCatalog.guidance(for: kind, language: language)
        for route in [guide.settingsURLString, PermissionGuidanceCatalog.privacySettingsURL] {
            if let url = URL(string: route), NSWorkspace.shared.open(url) { return }
        }
        presentError(language.text("settings.systemSettingsFailed"), detail: guide.settingsPathDescription)
    }

    private func startTrial() {
        if let trial, trial.isRunning {
            activateTrial(trial)
            return
        }
        guard let executable = Bundle.main.executableURL else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = [TrialPanel.argument, String(getpid()), language.rawValue]
        do {
            try process.run()
            trial = process
            activateTrial(process)
        } catch {
            presentError(language.text("settings.trialFailed"), detail: error.localizedDescription)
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
        alert.addButton(withTitle: language.text("common.ok"))
        if let window = settings.window { alert.beginSheetModal(for: window) }
        else { alert.runModal() }
    }
}
