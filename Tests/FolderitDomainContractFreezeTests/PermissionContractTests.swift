import Testing
@testable import FolderitDomain
@testable import FolderitServices

struct PermissionContractTests {
    @Test("Accessibility guidance uses the Accessibility settings fallback and refresh recovery")
    func accessibilityGuidanceUsesSpecificFallback() {
        let guidance = PermissionGuidanceCatalog.guidance(for: .accessibility)

        #expect(guidance.kind == .accessibility)
        #expect(guidance.settingsButtonTitle == "打开辅助功能设置")
        #expect(guidance.settingsURLString == "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        #expect(guidance.settingsPathDescription == "系统设置 → \(PermissionGuidanceCatalog.privacyPaneName) → \(PermissionGuidanceCatalog.accessibilityPaneName)")
        #expect(guidance.refreshActionTitle == "刷新权限")
    }

    @Test("Finder Automation points to its privacy pane and retains a general recovery route")
    func automationGuidanceOffersSpecificRoute() {
        let guidance = PermissionGuidanceCatalog.guidance(for: .automation)

        #expect(guidance.kind == .automation)
        #expect(guidance.settingsButtonTitle == "打开自动化设置")
        #expect(guidance.settingsURLString == PermissionGuidanceCatalog.privacySettingsURL + "?Privacy_Automation")
        #expect(guidance.settingsPathDescription == "系统设置 → \(PermissionGuidanceCatalog.privacyPaneName) → 自动化")
        #expect(guidance.refreshActionTitle == "刷新权限")
    }

    @Test("Missing-permission guidance follows the current permission state")
    func missingPermissionGuidanceMatchesState() {
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.allGranted).isEmpty)
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.accessibilityMissing).map(\.kind) == [PermissionKind.accessibility])
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.automationMissing).map(\.kind) == [PermissionKind.automation])
        #expect(PermissionGuidanceCatalog.missingGuidance(for: PermissionState.bothMissing).map(\.kind) == [PermissionKind.accessibility, PermissionKind.automation])
    }
}
