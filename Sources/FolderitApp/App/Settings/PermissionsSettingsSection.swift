import FolderitDomain
import FolderitServices
import SwiftUI

struct PermissionsSettingsSection: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void

    private var language: FolderitLanguage { state.language }

    var body: some View {
        NativeSettingsForm {
            Section {
                PermissionRowContent(state: state, kind: .accessibility, isSetup: false, act: act)
                PermissionRowContent(state: state, kind: .automation, isSetup: false, act: act)
            } header: {
                HStack {
                    Text(language.text("settings.permissions"))
                    Spacer()
                    PermissionRefreshButton(state: state, act: act)
                }
            }

            if let permission = state.permission, permission != .allGranted {
                Section {
                    DisclosureGroup(language.text("settings.permissionHelp"), isExpanded: $state.showsHelp) {
                        PermissionHelpContent(state: state, act: act)
                            .padding(.top, 6)
                    }
                }
            }
        }
    }
}

struct OnboardingPermissionSection: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @Environment(\.colorSchemeContrast) private var contrast

    private var language: FolderitLanguage { state.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(language.text("settings.permissions"))
                    .font(.system(size: 15, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                PermissionRefreshButton(state: state, act: act)
            }

            VStack(spacing: 0) {
                PermissionRowContent(state: state, kind: .accessibility, isSetup: true, act: act)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                Divider().padding(.leading, 14)
                PermissionRowContent(state: state, kind: .automation, isSetup: true, act: act)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(
                                contrast == .increased ? Color(nsColor: .separatorColor) : Color.primary.opacity(0.08),
                                lineWidth: 1
                            )
                    )
            )

            if let permission = state.permission, permission != .allGranted {
                DisclosureGroup(language.text("settings.permissionHelp"), isExpanded: $state.showsHelp) {
                    PermissionHelpContent(state: state, act: act)
                        .padding(.top, 6)
                }
                .font(.callout)
                .padding(.top, 2)
            }
        }
    }
}

private struct PermissionRefreshButton: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void

    private var language: FolderitLanguage { state.language }

    private var refreshTitle: String {
        switch state.refreshStatus {
        case .idle: language.text("settings.recheck")
        case .refreshing: language.text("settings.rechecking")
        case .checked: language.text("settings.rechecked")
        }
    }

    var body: some View {
        Button {
            act(.refresh)
        } label: {
            Label(refreshTitle, systemImage: "arrow.clockwise")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(state.refreshStatus == .refreshing ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
        .controlSize(.small)
        .disabled(state.refreshStatus == .refreshing || state.isRequestingFinder)
        .accessibilityLabel(language.text("settings.recheckPermissions"))
        .accessibilityValue(refreshTitle)
        .accessibilityIdentifier("settings.refresh")
    }
}

private struct PermissionRowContent: View {
    @Bindable var state: SettingsWindowState
    let kind: PermissionKind
    let isSetup: Bool
    let act: (SettingsAction) -> Void

    private var language: FolderitLanguage { state.language }
    private var isAccessibility: Bool { kind == .accessibility }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(isAccessibility ? language.text("settings.accessibility") : language.text("settings.finderAutomation"))
                        .fontWeight(isSetup ? .medium : .regular)
                    if !isAccessibility {
                        Text(language.text("settings.optional"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            control
        }
        .accessibilityElement(children: .contain)
    }

    private var detail: String {
        if isAccessibility { return language.text("settings.accessibilityDetail") }
        switch state.permissions?.finderAutomation {
        case .denied: return language.text("settings.finderDenied")
        case .finderNotRunning: return language.text("settings.finderNotRunning")
        case .unavailable(let code):
            return code.map { language.text("settings.finderPermissionError", $0) }
                ?? language.text("settings.finderPermissionUnknown")
        default: return language.text("settings.finderAutomationDetail")
        }
    }

    @ViewBuilder
    private var control: some View {
        if let permissions = state.permissions {
            let allowed = isAccessibility
                ? permissions.accessibilityGranted
                : permissions.finderAutomation == .granted
            if allowed {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .accessibilityHidden(true)
                    Text(language.text("settings.permissionAllowed"))
                        .foregroundStyle(.secondary)
                }
                .fixedSize()
            } else if isAccessibility {
                let openSettings = state.usesAccessibilitySettings
                let button = Button(
                    openSettings
                        ? language.text("settings.openSettings")
                        : language.text("settings.enableAccessibility")
                ) {
                    act(openSettings ? .systemSettings(.accessibility) : .request(.accessibility))
                }
                .accessibilityIdentifier("settings.accessibility")

                if isSetup {
                    button
                        .primaryNativeButton()
                        .keyboardShortcut(.defaultAction)
                } else {
                    button.buttonStyle(.borderedProminent)
                }
            } else if state.isRequestingFinder {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(language.text("settings.waitingPermission"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else {
                switch permissions.finderAutomation {
                case .granted:
                    EmptyView()
                case .needsConsent:
                    finderButton(language.text("settings.connectFinder"), action: .request(.automation))
                case .denied, .unavailable:
                    finderButton(language.text("settings.openSettings"), action: .systemSettings(.automation))
                case .finderNotRunning:
                    finderButton(language.text("settings.openFinder"), action: .openFinder)
                }
            }
        } else {
            Text(language.text("settings.permissionChecking"))
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func finderButton(_ title: String, action: SettingsAction) -> some View {
        let button = Button(title) { act(action) }
            .accessibilityIdentifier("settings.automation")
        if isSetup {
            button.secondaryNativeButton()
        } else {
            button.buttonStyle(.bordered)
        }
    }
}

private struct PermissionHelpContent: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void

    private var language: FolderitLanguage { state.language }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if state.permission?.accessibilityGranted == false {
                Text(
                    language.text(
                        "settings.accessibilityHelp",
                        PermissionGuidanceCatalog.privacyPaneName(in: language),
                        PermissionGuidanceCatalog.accessibilityPaneName(in: language)
                    )
                )
                HStack(spacing: 14) {
                    Button(language.text("permissions.openAccessibility")) {
                        act(.systemSettings(.accessibility))
                    }
                    Button(language.text("settings.revealInFinder")) {
                        act(.revealApp)
                    }
                }
            }
            switch state.permissions?.finderAutomation {
            case .needsConsent:
                Text(language.text("settings.finderConsentHelp"))
            case .denied, .unavailable:
                Text(language.text("settings.finderAutomationHelp"))
            default:
                EmptyView()
            }
        }
        .font(.callout)
        .buttonStyle(.link)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
