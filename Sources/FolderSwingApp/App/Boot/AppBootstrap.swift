import AppKit
import FolderSwingDomain
import FolderSwingServices

@MainActor
final class AppBootstrap {
    private let logger = Log()
    private let permissionManager = PermissionManager()
    private let frontAppMonitor = FrontAppMonitor()
    private let finderContextService = FinderContextService(provider: AppleScriptFinderContextProvider())
    private let overlayController = PanelOverlayController()
    private let pathTransferService = PathTransferService()
    private lazy var favoritesStore = FavoritesStore(fileURL: storageDirectory.appendingPathComponent("favorites.json"))
    private lazy var recentsStore = RecentsStore(fileURL: storageDirectory.appendingPathComponent("recents.json"))
    private lazy var getRecommendedItemsUseCase = GetRecommendedItemsUseCase(
        finderContextService: finderContextService,
        favoritesRepository: favoritesStore,
        recentsRepository: recentsStore
    )
    private lazy var recordRecentUseCase = RecordRecentUseCase(recentsRepository: recentsStore)
    private lazy var applySelectedPathUseCase = ApplySelectedPathUseCase(
        pathTransferService: pathTransferService,
        recordRecentUseCase: recordRecentUseCase
    )
    private lazy var toggleFavoriteUseCase = ToggleFavoriteUseCase(favoritesRepository: favoritesStore)
    private lazy var detector = DialogDetector(
        frontAppMonitor: frontAppMonitor,
        snapshotProvider: SystemWindowSnapshotProvider(),
        inspector: AXDialogInspector(),
        logger: logger
    )
    private let menuBarController = MenuBarController()
    private let storageDirectory = AppBootstrap.makeStorageDirectoryURL()
    private lazy var overlaySessionController = OverlaySessionController(
        overlayController: overlayController,
        loadRecommendedItems: { [getRecommendedItemsUseCase] dialog, includeFinderContext in
            await getRecommendedItemsUseCase.execute(
                dialog: dialog,
                includeFinderContext: includeFinderContext
            )
        },
        onRecommendationCountChanged: { [menuBarController] count in
            menuBarController.updateRecommendedItemCount(count)
        }
    )

    private var permissionState: PermissionState = .bothMissing
    private var flowState = DialogFlowState()
    private var currentDialog: DialogContext?

    func start() {
        menuBarController.onRefreshPermissions = { [weak self] in
            Task { @MainActor [weak self] in
                await self?.refreshPermissionsAndStartDetection()
            }
        }
        menuBarController.onOpenPermissionGuide = { [weak self] in
            self?.showPermissionGuide()
        }
        menuBarController.onRevealManagedApp = {
            AppRuntimeIdentity.revealStableAppBundleInFinder()
        }
        menuBarController.onPreviewOverlay = { [weak self] in
            self?.previewOverlay()
        }
        menuBarController.installMenu()
        overlayController.onSelectItem = { [weak self] item in
            Task { @MainActor [weak self] in
                await self?.apply(item: item)
            }
        }
        overlayController.onToggleFavorite = { [weak self] item in
            Task { @MainActor [weak self] in
                await self?.toggleFavorite(item: item)
            }
        }

        if ProcessInfo.processInfo.environment["FOLDERSWING_PREVIEW_OVERLAY"] == "1" {
            previewOverlay()
        }

        Task { [weak self] in
            await self?.refreshPermissionsAndStartDetection()
        }
    }

    func stop() {
        detector.stop()
        overlaySessionController.hideOverlay()
    }

    private func refreshPermissionsAndStartDetection() async {
        detector.stop()
        overlaySessionController.hideOverlay()
        currentDialog = nil

        do {
            try FileManager.default.createDirectory(at: storageDirectory, withIntermediateDirectories: true)
        } catch {
            await logger.record(.warning, "storage_directory_create_failed", metadata: [
                "path": storageDirectory.path,
                "error": String(describing: error),
            ])
        }

        permissionState = await permissionManager.refreshStatus()
        menuBarController.updatePermissionState(permissionState)
        menuBarController.updateRecommendedItemCount(0)
        await logger.record(.info, "permission_state", metadata: ["state": permissionState.rawValue])

        if !permissionState.accessibilityGranted {
            permissionManager.requestAccessibilityPrompt()
        }

        if !permissionState.automationGranted {
            permissionManager.requestAutomationPrompt()
        }

        showPermissionRecoveryGuidanceIfNeeded(for: permissionState)

        if !permissionState.accessibilityGranted {
            flowState = flowState.reducing(.degraded, reason: OverlayDegradeReason.permissionsMissing.rawValue)
            menuBarController.updateDialogState(flowState.stage.rawValue)
            return
        }

        detector.onDialogChanged = { [weak self] dialog in
            self?.handleDialogChange(dialog)
        }
        detector.start()
    }

    private func handleDialogChange(_ dialog: DialogContext?) {
        currentDialog = dialog

        Task { [weak self] in
            guard let self else { return }

            let previousCount = menuBarController.recommendedItemCount
            let updatedFlowState = await overlaySessionController.handle(dialog: dialog, permissionState: permissionState)
            flowState = updatedFlowState
            menuBarController.updateDialogState(updatedFlowState.stage.rawValue)

            if menuBarController.recommendedItemCount != previousCount {
                await logger.record(.info, "recommended_items_refreshed", metadata: [
                    "count": "\(menuBarController.recommendedItemCount)",
                    "automationGranted": "\(permissionState.automationGranted)",
                ])
            }

            await logger.record(.info, "flow_state_changed", metadata: ["stage": updatedFlowState.stage.rawValue])
        }
    }

    private func apply(item: OverlayItem) async {
        guard let dialog = currentDialog else { return }

        overlayController.clearMessage()

        do {
            try await applySelectedPathUseCase.execute(item: item, dialog: dialog)
            flowState = flowState.reducing(.applySucceeded, reason: item.kind.rawValue)
            menuBarController.updateDialogState(flowState.stage.rawValue)
            overlaySessionController.hideOverlay()

            await logger.record(.info, "path_apply_succeeded", metadata: [
                "dialogID": dialog.id,
                "itemKind": item.kind.rawValue,
            ])
        } catch {
            overlayController.showMessage("Couldn't switch the dialog to this folder.")
            await logger.record(.warning, "path_apply_failed", metadata: [
                "dialogID": dialog.id,
                "itemKind": item.kind.rawValue,
                "error": String(describing: error),
            ])
        }
    }

    private func toggleFavorite(item: OverlayItem) async {
        do {
            let result = try await toggleFavoriteUseCase.execute(item: item)
            overlayController.showMessage(result == .saved ? "Saved to Favorites." : "Removed from Favorites.")

            if let currentDialog {
                let updatedFlowState = await overlaySessionController.handle(dialog: currentDialog, permissionState: permissionState)
                flowState = updatedFlowState
                menuBarController.updateDialogState(updatedFlowState.stage.rawValue)
            }

            await logger.record(.info, "favorite_toggled", metadata: [
                "path": item.path,
                "result": result == .saved ? "saved" : "removed",
            ])
        } catch {
            overlayController.showMessage("Couldn't update Favorites.")
            await logger.record(.warning, "favorite_toggle_failed", metadata: [
                "path": item.path,
                "error": String(describing: error),
            ])
        }
    }

    private func showPermissionGuide() {
        let guidance = PermissionGuidanceCatalog.missingGuidance(for: permissionState)
        presentPermissionGuidance(guidance.isEmpty ? PermissionGuidanceCatalog.allGuidance : guidance)
    }

    private func showPermissionRecoveryGuidanceIfNeeded(for state: PermissionState) {
        let guidance = PermissionGuidanceCatalog.missingGuidance(for: state)
        guard !guidance.isEmpty else { return }
        presentPermissionGuidance(guidance)
    }

    private func presentPermissionGuidance(_ guidance: [PermissionGuidance]) {
        guard !guidance.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = guidance.count == 1 ? "FolderSwing needs \(guidance[0].kind == .accessibility ? "Accessibility" : "Finder Automation")" : "FolderSwing Permissions"
        alert.informativeText = guidance
            .enumerated()
            .map { index, entry in
                """
                \(index + 1). \(entry.promptDescription)
                   If the permission still shows as missing, open \(entry.settingsPathDescription), enable FolderSwing, then return here and choose \(entry.refreshActionTitle).
                   If System Settings does not auto-list FolderSwing, add \(AppRuntimeIdentity.stableBundleDisplayPath()) manually from the “+” picker.
                """
            }
            .joined(separator: "\n\n")

        guidance.forEach { entry in
            alert.addButton(withTitle: entry.settingsButtonTitle)
        }
        alert.addButton(withTitle: "Close")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            openSystemSettings(urlString: guidance[0].settingsURLString)
        case .alertSecondButtonReturn where guidance.count > 1:
            openSystemSettings(urlString: guidance[1].settingsURLString)
        default:
            break
        }
    }

    private func openSystemSettings(urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }

    private func previewOverlay() {
        NSApp.activate(ignoringOtherApps: true)

        let visibleFrame = NSScreen.main?.visibleFrame ?? CGRect(x: 200, y: 200, width: 1280, height: 800)
        let dialog = DialogContext(
            id: "preview-dialog",
            ownerPID: Int32(ProcessInfo.processInfo.processIdentifier),
            windowID: 0,
            frame: CGRect(
                x: visibleFrame.midX - 260,
                y: visibleFrame.midY - 80,
                width: 520,
                height: 320
            ),
            kind: .openPanel,
            appBundleID: Bundle.main.bundleIdentifier ?? "FolderSwing.preview",
            title: "Preview"
        )
        let items = [
            OverlayItem(id: "finder:/Users/lcc/Workspace", title: "Workspace", subtitle: "/Users/lcc", path: "/Users/lcc/Workspace", kind: .finderContext, isDefault: true),
            OverlayItem(id: "favorite:/Users/lcc/Projects", title: "Projects", subtitle: "/Users/lcc", path: "/Users/lcc/Projects", kind: .favorite, isDefault: false),
            OverlayItem(id: "recent:/Users/lcc/Downloads", title: "Downloads", subtitle: "/Users/lcc", path: "/Users/lcc/Downloads", kind: .recent, isDefault: false),
        ]

        currentDialog = dialog
        flowState = DialogFlowState().reducing(.dialogDetected, reason: dialog.kind.rawValue).reducing(.eligibilityConfirmed)
        menuBarController.updateDialogState(flowState.stage.rawValue)
        menuBarController.updateRecommendedItemCount(items.count)
        overlayController.show(dialog: dialog, items: items)
    }

    private static func makeStorageDirectoryURL() -> URL {
        let baseDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return baseDirectory.appendingPathComponent("FolderSwing", isDirectory: true)
    }
}
