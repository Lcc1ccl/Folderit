import CoreGraphics
import Foundation
import Testing
@testable import FolderitDomain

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

    @Test("OverlayEligibility accepts capable panels from any application")
    func overlayEligibilityIsCapabilityBased() {
        let eligibility = OverlayEligibility.evaluate(
            permissionState: .allGranted,
            dialog: makeDialog(kind: .openPanel, appBundleID: "com.example.unsupported")
        )

        #expect(eligibility.status == .eligible)
        #expect(eligibility.reason == nil)
    }

    @Test("PathApplyResult helpers preserve status and reason")
    func pathApplyResultHelpers() {
        #expect(PathApplyResult.attempted.status == .attempted)
        #expect(PathApplyResult.attempted.reason == nil)

        #expect(PathApplyResult.verified.status == .verified)
        #expect(PathApplyResult.verified.reason == nil)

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

        let applying = shown.reducing(.applyAttempted)
        #expect(applying.stage == .applying)

        let applied = applying.reducing(.applyVerified)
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
        #expect(idle.reducing(.applyAttempted) == idle)
        #expect(idle.reducing(.applyVerified) == idle)

        let shown = idle.reducing(.dialogDetected).reducing(.eligibilityConfirmed).reducing(.overlayShown)
        #expect(shown.reducing(.eligibilityConfirmed) == shown)
    }

    @Test("FolderitError equality preserves payloads")
    func folderitErrorEquality() {
        #expect(FolderitError.permissionDenied(.automationMissing) == .permissionDenied(.automationMissing))
        #expect(FolderitError.pathApplyFailed(.targetPathMissing) == .pathApplyFailed(.targetPathMissing))
        #expect(FolderitError.unsupportedDialog == .unsupportedDialog)
        #expect(FolderitError.finderUnavailable != .overlayUnavailable)
    }

    private func makeDialog(kind: DialogKind, appBundleID: String = "com.google.Chrome") -> DialogContext {
        DialogContext(
            id: "dialog-1",
            ownerPID: 42,
            windowID: 7,
            frame: CGRect(x: 10, y: 20, width: 640, height: 480),
            kind: kind,
            appBundleID: appBundleID,
            createdAt: Date(timeIntervalSince1970: 1),
            title: "Dialog"
        )
    }
}
