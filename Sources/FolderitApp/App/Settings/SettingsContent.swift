import FolderitDomain
import SwiftUI

struct SettingsContent: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    var onPreferredContentHeight: (@MainActor (CGFloat) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var stateAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.20) }

    private var isSetup: Bool { state.page == .onboarding }
    private var language: FolderitLanguage { state.language }
    private var canTry: Bool { state.permission?.accessibilityGranted == true }

    var body: some View {
        Group {
            if isSetup {
                onboardingBody
            } else {
                settingsBody
            }
        }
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
            }
        }
        .id(state.selectedSection)
        .environment(\.onPreferredContentHeight, onPreferredContentHeight)
    }

    // MARK: - Onboarding Guide

    private var onboardingBody: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        SetupMasthead(
                            mode: state.trialMode,
                            playback: state.guidePlayback,
                            glassTransparency: state.glassTransparency,
                            language: language
                        )
                        .id("top")

                        OnboardingPermissionSection(state: state, act: act)
                            .id("permissions")
                    }
                    .frame(maxWidth: 760)
                    .padding(.horizontal, 28)
                    .padding(.top, 14)
                    .padding(.bottom, 20)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: state.showsHelp) { _, expanded in
                    if expanded {
                        withAnimation(stateAnimation) { reader.scrollTo("permissions", anchor: .bottom) }
                    }
                }
                .onChange(of: state.page) { _, _ in reader.scrollTo("top", anchor: .top) }
            }

            onboardingFooter
                .background(.bar)
                .overlay(alignment: .top) {
                    if contrast == .increased { Divider() }
                }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var onboardingFooter: some View {
        HStack(spacing: 12) {
            Button {
                act(.openSettings)
            } label: {
                Label(language.text("settings.openSettings"), systemImage: "gearshape")
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(",", modifiers: .command)
            .help(language.text("settings.openSettingsHelp"))
            .accessibilityIdentifier("settings.openSettings")

            Spacer(minLength: 0)

            Button(!canTry ? language.text("settings.setUpLater") : language.text("settings.done")) {
                act(.close)
            }
            .secondaryNativeButton()
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("settings.close")

            if canTry {
                Button(language.text("settings.tryPanel")) { act(.tryPanel) }
                    .primaryNativeButton()
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("settings.tryPanel")
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
    }
}
