import FolderitDomain
import FolderitServices
import Testing

@testable import FolderitApp

@MainActor
struct SettingsWindowStateTests {
    @Test func trialInstructionsMatchActualCapability() {
        let state = SettingsWindowState()
        #expect(state.trialMode == .setup)
        #expect(state.capabilityStatus == .checking)
        #expect(state.searchOverlayPosition == .vertical)

        for automation in [FinderAutomationAuthorization.needsConsent, .granted] {
            state.updatePermissions(PermissionSnapshot(accessibilityGranted: false, finderAutomation: automation))
            #expect(state.trialMode == .setup)
            #expect(state.capabilityStatus == .needsAccessibility)
        }

        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .needsConsent))
        #expect(state.trialMode == .search)
        #expect(state.capabilityStatus == .available(.finderUnavailable))
        state.updatePreferences(automaticNavigation: false, showsMenuBarIcon: true, appearance: .system,
                                searchOverlayPosition: .vertical)
        #expect(state.capabilityStatus == .available(.switchedOff))
        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .granted))
        #expect(state.trialMode == .search)
        #expect(state.capabilityStatus == .available(.switchedOff))
        state.updatePreferences(automaticNavigation: true, showsMenuBarIcon: true, appearance: .system,
                                searchOverlayPosition: .horizontal)
        #expect(state.searchOverlayPosition == .horizontal)
        #expect(state.trialMode == .navigation)
        #expect(state.capabilityStatus == .available(.enabled))
    }

    @Test func reopeningKeepsSystemSettingsRouteAfterRequestAndRevocation() {
        let state = SettingsWindowState()
        #expect(!state.usesAccessibilitySettings)
        state.followAccessibilityInstructions()
        #expect(state.showsHelp)
        state.present(.settings)
        #expect(!state.showsHelp)
        #expect(state.usesAccessibilitySettings)

        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .granted))
        state.updatePermissions(PermissionSnapshot(accessibilityGranted: false, finderAutomation: .granted))
        #expect(state.trialMode == .setup)
        #expect(state.capabilityStatus == .needsAccessibility)
        #expect(state.usesAccessibilitySettings)
    }

    @Test func periodicUpdatesDoNotMasqueradeAsAUserInitiatedCheck() {
        let state = SettingsWindowState()
        let permissions = PermissionSnapshot(accessibilityGranted: false, finderAutomation: .needsConsent)
        state.updatePermissions(permissions)
        #expect(state.refreshStatus == .idle)
        state.beginRefresh()
        #expect(state.refreshStatus == .refreshing)
        state.updatePermissions(permissions)
        #expect(state.refreshStatus == .checked)
    }
}
