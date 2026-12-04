import FolderitDomain
import SwiftUI

struct NavigationSettingsSection: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void

    private var language: FolderitLanguage { state.language }

    var body: some View {
        NativeSettingsForm {
            statusSection
            fileDialogSection
            finderSection
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        switch state.capabilityStatus {
        case .checking:
            Section {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(language.text("settings.checkingPermissions"))
                        .foregroundStyle(.secondary)
                }
            }
        case .needsAccessibility:
            Section {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .accessibilityHidden(true)
                    Text(language.text("settings.accessibilityNeeded"))
                    Spacer(minLength: 8)
                    Button(language.text("settings.openPermissions")) {
                        act(.selectSection(.permissions))
                    }
                    .buttonStyle(.borderedProminent)
                }
                .accessibilityIdentifier("settings.capability.permissionRequired")
            }
        case .available(let navigation):
            Section {
                HStack(spacing: 14) {
                    NativeStatusLabel(
                        title: navigation == .enabled
                            ? language.text("settings.capabilityOn")
                            : language.text("settings.capabilityOff"),
                        color: navigation == .enabled ? .green : Color(nsColor: .tertiaryLabelColor)
                    )
                    .accessibilityIdentifier("settings.capability.navigation")

                    NativeStatusLabel(
                        title: language.text("settings.searchOn"),
                        color: .green
                    )
                    .accessibilityIdentifier("settings.capability.search")

                    Spacer(minLength: 8)

                    if navigation == .finderUnavailable {
                        Button(language.text("settings.openPermissions")) {
                            act(.selectSection(.permissions))
                        }
                    }

                    Button(language.text("settings.tryPanel")) {
                        act(.tryPanel)
                    }
                    .accessibilityIdentifier("settings.tryPanel")
                }
            } footer: {
                if navigation == .finderUnavailable {
                    Text(language.text("settings.connectForNavigation"))
                }
            }
        }
    }

    private var fileDialogSection: some View {
        Section(language.text("settings.group.dialog")) {
            animatedToggleRow(
                title: language.text("settings.autoNavigate"),
                isOn: Binding(
                    get: { state.automaticNavigation },
                    set: { act(.setAutomaticNavigation($0)) }
                ),
                accessibilityHint: language.text("settings.autoNavigateHint"),
                accessibilityIdentifier: "settings.automaticNavigation"
            ) {
                AutoNavigateDemoPreview(isActive: state.automaticNavigation)
            }

            animatedToggleRow(
                title: language.text("settings.echo"),
                isOn: Binding(
                    get: { state.showsAutoNavigationEcho },
                    set: { act(.setAutoNavigationEcho($0)) }
                ),
                accessibilityIdentifier: "settings.autoNavigationEcho"
            ) {
                AutoNavigationEchoDemoPreview(
                    isActive: state.automaticNavigation && state.showsAutoNavigationEcho
                )
            }
            .disabled(!state.automaticNavigation)

            animatedToggleRow(
                title: language.text("settings.doubleOption"),
                isOn: Binding(
                    get: { state.doubleTapOptionEnabled },
                    set: { act(.setDoubleTapOption($0)) }
                ),
                accessibilityIdentifier: "settings.doubleTapOption"
            ) {
                DoubleOptionDemoPreview(isActive: state.doubleTapOptionEnabled)
            }
        }
    }

    private var finderSection: some View {
        Section {
            animatedToggleRow(
                title: language.text("settings.finderTypeSearch"),
                isOn: Binding(
                    get: { state.finderTypeSearchEnabled },
                    set: { act(.setFinderTypeSearch($0)) }
                ),
                accessibilityHint: language.text("settings.finderTypeSearchHint"),
                accessibilityIdentifier: "settings.finderTypeSearch"
            ) {
                FinderTypeSearchDemoPreview(isActive: state.finderTypeSearchEnabled)
            }
        } header: {
            Text(language.text("settings.group.finder"))
        } footer: {
            if let problem = state.finderTypeSearchProblem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .symbolRenderingMode(.multicolor)
            }
        }
    }

    private func animatedToggleRow<Preview: View>(
        title: String,
        isOn: Binding<Bool>,
        accessibilityHint: String? = nil,
        accessibilityIdentifier: String,
        @ViewBuilder preview: () -> Preview
    ) -> some View {
        HStack(alignment: .center, spacing: 14) {
            preview()

            Text(title)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 12)

            Toggle(title, isOn: isOn)
                .labelsHidden()
                .accessibilityIdentifier(accessibilityIdentifier)
                .accessibilityHint(accessibilityHint ?? "")
        }
        .padding(.vertical, 2)
    }
}
