import Foundation
import FolderitDomain

@MainActor
public final class OverlaySessionController {
    private let overlayController: any OverlayControlling
    private let loadRecommendedItems: @Sendable (DialogContext, Bool) async -> [OverlayItem]
    private let onRecommendationCountChanged: @MainActor (Int) -> Void

    private var isOverlayVisible = false
    public private(set) var flowState = DialogFlowState()

    public init(
        overlayController: any OverlayControlling,
        loadRecommendedItems: @escaping @Sendable (DialogContext, Bool) async -> [OverlayItem],
        onRecommendationCountChanged: @escaping @MainActor (Int) -> Void
    ) {
        self.overlayController = overlayController
        self.loadRecommendedItems = loadRecommendedItems
        self.onRecommendationCountChanged = onRecommendationCountChanged
    }

    @discardableResult
    public func handle(dialog: DialogContext?, permissionState: PermissionState) async -> DialogFlowState {
        if let dialog {
            flowState = flowState.reducing(.dialogDetected, reason: dialog.kind.rawValue)

            let eligibility = OverlayEligibility.evaluate(permissionState: permissionState, dialog: dialog)
            switch eligibility.status {
            case .eligible:
                flowState = flowState.reducing(.eligibilityConfirmed, reason: nil)

                let items = await loadRecommendedItems(dialog, permissionState.automationGranted)
                onRecommendationCountChanged(items.count)

                if isOverlayVisible {
                    overlayController.update(dialog: dialog, items: items)
                } else {
                    overlayController.show(dialog: dialog, items: items)
                    isOverlayVisible = overlayController.isVisible
                }

                if overlayController.isVisible {
                    isOverlayVisible = true
                    flowState = flowState.reducing(.overlayShown, reason: nil)
                }

            case .degraded, .blocked:
                flowState = flowState.reducing(.degraded, reason: eligibility.reason?.rawValue)
                onRecommendationCountChanged(0)

                if isOverlayVisible {
                    overlayController.hide()
                    isOverlayVisible = false
                }
            }
        } else {
            flowState = flowState.reducing(.dialogDismissed, reason: nil)
            onRecommendationCountChanged(0)

            if isOverlayVisible {
                overlayController.hide()
                isOverlayVisible = false
            }
        }

        return flowState
    }

    public func hideOverlay() {
        guard isOverlayVisible else { return }
        overlayController.hide()
        isOverlayVisible = false
        onRecommendationCountChanged(0)
    }
}
