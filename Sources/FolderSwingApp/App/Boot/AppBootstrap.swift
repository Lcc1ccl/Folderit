import AppKit
import FolderSwingDomain
import FolderSwingServices

@MainActor
final class AppBootstrap {
    private let logger = Log()
    private let permissionManager = PermissionManager()
    private let frontAppMonitor = FrontAppMonitor()
    private lazy var detector = DialogDetector(
        frontAppMonitor: frontAppMonitor,
        snapshotProvider: SystemWindowSnapshotProvider(),
        inspector: AXDialogInspector(),
        logger: logger
    )
    private let menuBarController = MenuBarController()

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
        permissionState = await permissionManager.refreshStatus()
        menuBarController.updatePermissionState(permissionState)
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
        if let dialog {
            flowState = flowState.reducing(.dialogDetected, reason: dialog.kind.rawValue)
            let eligibility = OverlayEligibility.evaluate(permissionState: permissionState, dialog: dialog)
            switch eligibility.status {
            case .eligible:
                flowState = flowState.reducing(.eligibilityConfirmed, reason: nil)
            case .degraded, .blocked:
                flowState = flowState.reducing(.degraded, reason: eligibility.reason?.rawValue)
            }
        } else {
            flowState = flowState.reducing(.dialogDismissed, reason: nil)
        }

        menuBarController.updateDialogState(flowState.stage.rawValue)
        Task {
            await logger.record(.info, "flow_state_changed", metadata: ["stage": flowState.stage.rawValue])
        }
    }
}
