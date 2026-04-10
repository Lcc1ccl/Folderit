import CoreGraphics
import Foundation
import Testing
@testable import FolderSwingDomain

struct ContractFreezeTests {
    @Test("PermissionState exposes derived booleans")
    func permissionStateDerivedBooleans() {
        #expect(PermissionState.allGranted.accessibilityGranted)
        #expect(PermissionState.allGranted.automationGranted)

        #expect(!PermissionState.accessibilityMissing.accessibilityGranted)
        #expect(PermissionState.accessibilityMissing.automationGranted)

        #expect(PermissionState.automationMissing.accessibilityGranted)
        #expect(!PermissionState.automationMissing.automationGranted)

        #expect(!PermissionState.bothMissing.accessibilityGranted)
        #expect(!PermissionState.bothMissing.automationGranted)
    }

    @Test("OverlayEligibility blocks missing dialog and accessibility")
    func overlayEligibilityBlockingCases() {
        let noDialog = OverlayEligibility.evaluate(permissionState: .allGranted, dialog: nil)
        #expect(noDialog.status == .blocked)
        #expect(noDialog.reason == .windowUnavailable)

        let missingAccessibility = OverlayEligibility.evaluate(permissionState: .bothMissing, dialog: makeDialog(kind: .openPanel))
        #expect(missingAccessibility.status == .blocked)
        #expect(missingAccessibility.reason == .permissionsMissing)
    }

    @Test("OverlayEligibility degrades unsupported dialogs")
    func overlayEligibilityDegradedCases() {
        let unsupported = OverlayEligibility.evaluate(permissionState: .allGranted, dialog: makeDialog(kind: .unknown))
        #expect(unsupported.status == .degraded)
        #expect(unsupported.reason == .unsupportedDialog)
    }

    @Test("OverlayEligibility is eligible when permissions and dialog are supported")
    func overlayEligibilityEligibleCase() {
        let eligibility = OverlayEligibility.evaluate(permissionState: .allGranted, dialog: makeDialog(kind: .chooseDirectory))
        #expect(eligibility.status == .eligible)
        #expect(eligibility.reason == nil)
    }

    @Test("OverlayEligibility still allows overlay when automation is missing")
    func overlayEligibilityAllowsAutomationMissing() {
        let eligibility = OverlayEligibility.evaluate(permissionState: .automationMissing, dialog: makeDialog(kind: .savePanel))
        #expect(eligibility.status == .eligible)
        #expect(eligibility.reason == nil)
    }

    @Test("PathApplyResult helpers preserve status and reason")
    func pathApplyResultHelpers() {
        #expect(PathApplyResult.applied.status == .applied)
        #expect(PathApplyResult.applied.reason == nil)

        let degraded = PathApplyResult.degraded(.automationUnavailable)
        #expect(degraded.status == .degraded)
        #expect(degraded.reason == .automationUnavailable)

        let failed = PathApplyResult.failed(.injectionFailed)
        #expect(failed.status == .failed)
        #expect(failed.reason == .injectionFailed)
    }

    @Test("DialogFlowState transitions freeze the intended state machine")
    func dialogFlowStateTransitions() {
        let detected = DialogFlowState().reducing(.dialogDetected, reason: DialogKind.openPanel.rawValue)
        #expect(detected.stage == .detected)
        #expect(detected.reason == DialogKind.openPanel.rawValue)

        let eligible = detected.reducing(.eligibilityConfirmed)
        #expect(eligible.stage == .eligible)

        let shown = eligible.reducing(.overlayShown)
        #expect(shown.stage == .shown)

        let applied = shown.reducing(.applySucceeded)
        #expect(applied.stage == .applied)

        let dismissed = applied.reducing(.dialogDismissed)
        #expect(dismissed.stage == .dismissed)

        let degraded = eligible.reducing(.degraded, reason: OverlayDegradeReason.overlayUnavailable.rawValue)
        #expect(degraded.stage == .degraded)
        #expect(degraded.reason == OverlayDegradeReason.overlayUnavailable.rawValue)
    }

    @Test("DialogFlowState ignores invalid transitions")
    func dialogFlowStateIgnoresInvalidTransitions() {
        let idle = DialogFlowState()
        #expect(idle.reducing(.overlayShown) == idle)
        #expect(idle.reducing(.applySucceeded) == idle)

        let shown = idle.reducing(.dialogDetected).reducing(.eligibilityConfirmed).reducing(.overlayShown)
        #expect(shown.reducing(.eligibilityConfirmed) == shown)
    }

    @Test("FolderSwingError equality preserves payloads")
    func folderSwingErrorEquality() {
        #expect(FolderSwingError.permissionDenied(.automationMissing) == .permissionDenied(.automationMissing))
        #expect(FolderSwingError.pathApplyFailed(.targetPathMissing) == .pathApplyFailed(.targetPathMissing))
        #expect(FolderSwingError.unsupportedDialog == .unsupportedDialog)
        #expect(FolderSwingError.finderUnavailable != .overlayUnavailable)
    }

    private func makeDialog(kind: DialogKind) -> DialogContext {
        DialogContext(
            id: "dialog-1",
            ownerPID: 42,
            windowID: 7,
            frame: CGRect(x: 10, y: 20, width: 640, height: 480),
            kind: kind,
            appBundleID: "com.example.app",
            createdAt: Date(timeIntervalSince1970: 1),
            title: "Dialog"
        )
    }
}
