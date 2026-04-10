import Testing
@testable import FolderSwingDomain
@testable import FolderSwingServices

struct PermissionContractTests {
    @Test("Accessibility guidance uses the Accessibility settings fallback and refresh recovery")
    func accessibilityGuidanceUsesSpecificFallback() {
        let guidance = PermissionGuidanceCatalog.guidance(for: .accessibility)

        #expect(guidance.kind == .accessibility)
        #expect(guidance.settingsButtonTitle == "Open Accessibility Settings")
        #expect(guidance.settingsURLString == "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        #expect(guidance.settingsPathDescription == "System Settings → Privacy & Security → Accessibility")
        #expect(guidance.refreshActionTitle == "Refresh Permissions")
    }

    @Test("Finder Automation guidance uses Privacy & Security fallback and refresh recovery")
    func automationGuidanceUsesPrivacyFallback() {
        let guidance = PermissionGuidanceCatalog.guidance(for: .automation)

        #expect(guidance.kind == .automation)
        #expect(guidance.settingsButtonTitle == "Open Privacy & Security")
        #expect(guidance.settingsURLString == "x-apple.systempreferences:com.apple.preference.security")
        #expect(guidance.settingsPathDescription == "System Settings → Privacy & Security → Automation")
        #expect(guidance.refreshActionTitle == "Refresh Permissions")
    }

    @Test("Missing-permission guidance follows the current permission state")
    func missingPermissionGuidanceMatchesState() {
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.allGranted).isEmpty)
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.accessibilityMissing).map(\.kind) == [PermissionKind.accessibility])
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.automationMissing).map(\.kind) == [PermissionKind.automation])
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.bothMissing).map(\.kind) == [PermissionKind.accessibility, PermissionKind.automation])
    }
}
