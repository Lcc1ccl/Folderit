import AppKit
import FolderSwingDomain
import FolderSwingServices

@MainActor
final class AppBootstrap {
    private let logger = Log()
    private let permissionManager = PermissionManager()
    private let frontAppMonitor = FrontAppMonitor()
    private let finderContextService = FinderContextService(provider: NullFinderContextProvider())
    private let overlayController = NoOpOverlayController()
    private lazy var favoritesStore = FavoritesStore(fileURL: storageDirectory.appendingPathComponent("favorites.json"))
    private lazy var recentsStore = RecentsStore(fileURL: storageDirectory.appendingPathComponent("recents.json"))
    private lazy var getRecommendedItemsUseCase = GetRecommendedItemsUseCase(
        finderContextService: finderContextService,
        favoritesRepository: favoritesStore,
        recentsRepository: recentsStore
    )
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
        loadRecommendedItems: { [getRecommendedItemsUseCase] includeFinderContext in
            await getRecommendedItemsUseCase.execute(includeFinderContext: includeFinderContext)
        },
        onRecommendationCountChanged: { [menuBarController] count in
            menuBarController.updateRecommendedItemCount(count)
        }
    )

    private var permissionState: PermissionState = .bothMissing
    private var flowState = DialogFlowState()

    func start() {
        menuBarController.installMenu()
        Task { [weak self] in
            await self?.refreshPermissionsAndStartDetection()
        }
    }

    func stop() {
        detector.stop()
    }

    private func refreshPermissionsAndStartDetection() async {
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

    private static func makeStorageDirectoryURL() -> URL {
        let baseDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return baseDirectory.appendingPathComponent("FolderSwing", isDirectory: true)
    }
}
