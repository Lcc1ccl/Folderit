import Carbon
import Testing
@testable import FolderitDomain
@testable import FolderitServices

struct PermissionContractTests {
    @Test("Finder automation keeps consent, refusal and inspection failures distinct")
    func finderAuthorizationReportsSystemResult() {
        #expect(FinderAutomationAuthorization(appleEventStatus: noErr) == .granted)
        #expect(FinderAutomationAuthorization(appleEventStatus: OSStatus(errAEEventWouldRequireUserConsent)) == .needsConsent)
        #expect(FinderAutomationAuthorization(appleEventStatus: OSStatus(errAEEventNotPermitted)) == .denied)
        #expect(FinderAutomationAuthorization(appleEventStatus: OSStatus(procNotFound)) == .finderNotRunning)
        #expect(FinderAutomationAuthorization(appleEventStatus: OSStatus(paramErr)) == .unavailable(OSStatus(paramErr)))
    }

    @Test("Only confirmed permission enables the corresponding runtime behavior")
    func permissionSnapshotRespectsExistingRuntimeContract() {
        #expect(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .granted).state == .allGranted)
        #expect(PermissionSnapshot(accessibilityGranted: false, finderAutomation: .granted).state == .accessibilityMissing)
        for automation in [FinderAutomationAuthorization.needsConsent, .denied, .finderNotRunning, .unavailable(nil)] {
            #expect(PermissionSnapshot(accessibilityGranted: true, finderAutomation: automation).state == .automationMissing)
            #expect(PermissionSnapshot(accessibilityGranted: false, finderAutomation: automation).state == .bothMissing)
        }
    }

    @Test("A legacy Boolean checker never claims the user denied permission")
    func booleanCheckerPreservesUnknownReason() async {
        struct BooleanChecker: AutomationPermissionChecking {
            let granted: Bool

            func canAutomateFinder() -> Bool { granted }
        }

        let granted = await PermissionManager(automationChecker: BooleanChecker(granted: true)).inspect()
        let unknown = await PermissionManager(automationChecker: BooleanChecker(granted: false)).inspect()
        #expect(granted.finderAutomation == .granted)
        #expect(unknown.finderAutomation == .unavailable(nil))
    }

    @Test("Accessibility guidance uses the Accessibility settings fallback and refresh recovery")
    func accessibilityGuidanceUsesSpecificFallback() {
        let language = FolderitLanguage.simplifiedChinese
        let guidance = PermissionGuidanceCatalog.guidance(for: .accessibility, language: language)

        #expect(guidance.kind == .accessibility)
        #expect(guidance.settingsButtonTitle == "打开辅助功能设置")
        #expect(guidance.settingsURLString == "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        #expect(guidance.settingsPathDescription == "系统设置 → \(PermissionGuidanceCatalog.privacyPaneName(in: language)) → \(PermissionGuidanceCatalog.accessibilityPaneName(in: language))")
        #expect(guidance.refreshActionTitle == "刷新权限")
    }

    @Test("Finder Automation points to its privacy pane and retains a general recovery route")
    func automationGuidanceOffersSpecificRoute() {
        let language = FolderitLanguage.simplifiedChinese
        let guidance = PermissionGuidanceCatalog.guidance(for: .automation, language: language)

        #expect(guidance.kind == .automation)
        #expect(guidance.settingsButtonTitle == "打开自动化设置")
        #expect(guidance.settingsURLString == PermissionGuidanceCatalog.privacySettingsURL + "?Privacy_Automation")
        #expect(guidance.settingsPathDescription == "系统设置 → \(PermissionGuidanceCatalog.privacyPaneName(in: language)) → 自动化")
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
