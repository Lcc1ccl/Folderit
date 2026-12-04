import FolderitServices
import SwiftUI

struct SettingsContent: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    var onPreferredContentHeight: (@MainActor (CGFloat) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var stateAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.20) }

    var body: some View {
        Group {
            if state.page == .onboarding {
                OnboardingGuide(state: state, act: act)
            } else {
                settingsBody
            }
        }
        .tint(Color(nsColor: FolderitPalette.accent))
        .animation(stateAnimation, value: state.permission)
        .animation(stateAnimation, value: state.showsHelp)
        .animation(stateAnimation, value: state.loginItemRequiresApproval)
        .task(id: state.refreshStatus) {
            guard state.refreshStatus == .checked else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            state.clearRefreshFeedback()
        }
    }

    // MARK: - Settings Tab Content

    @ViewBuilder
    private var settingsBody: some View {
        Group {
            switch state.selectedSection {
            case .general:
                GeneralSettingsSection(state: state, act: act)
            case .navigation:
                NavigationSettingsSection(state: state, act: act)
            case .appearance:
                AppearanceSettingsSection(state: state, act: act)
            case .permissions:
                PermissionsSettingsSection(state: state, act: act)
            case .about:
                AboutSettingsSection(state: state, act: act)
            }
        }
        .id(state.selectedSection)
        .environment(\.onPreferredContentHeight, onPreferredContentHeight)
    }
}
