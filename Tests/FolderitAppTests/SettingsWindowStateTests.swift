import FolderitDomain
import FolderitServices
import Testing

@testable import FolderitApp

@MainActor
struct SettingsWindowStateTests {
    @Test func trialInstructionsMatchActualCapability() {
        let state = SettingsWindowState()
        #expect(state.trialMode == .setup)

        for permission in [PermissionState.bothMissing, .accessibilityMissing] {
            state.update(permission: permission, automaticNavigation: true)
            #expect(state.trialMode == .setup)
        }

        state.update(permission: .automationMissing, automaticNavigation: true)
        #expect(state.trialMode == .search)
        state.update(permission: .allGranted, automaticNavigation: false)
        #expect(state.trialMode == .search)
        state.update(permission: .allGranted, automaticNavigation: true)
        #expect(state.trialMode == .navigation)
    }

    @Test func reopeningKeepsRecoveryAvailableUntilGranted() {
        let state = SettingsWindowState()
        state.didRequest(.accessibility)
        state.didRequest(.automation)
        state.showsHelp = true
        state.present(.settings)
        #expect(!state.showsHelp)
        #expect(state.requested == [.accessibility, .automation])

        state.update(permission: .automationMissing, automaticNavigation: false)
        #expect(state.requested == [.automation])
        state.update(permission: .allGranted, automaticNavigation: false)
        #expect(state.requested.isEmpty)
    }

    @Test func periodicUpdatesDoNotMasqueradeAsAUserInitiatedCheck() {
        let state = SettingsWindowState()
        state.update(permission: .bothMissing, automaticNavigation: true)
        #expect(state.refreshStatus == .idle)
        state.beginRefresh()
        #expect(state.refreshStatus == .refreshing)
        state.update(permission: .bothMissing, automaticNavigation: true)
        #expect(state.refreshStatus == .checked)
    }
}
