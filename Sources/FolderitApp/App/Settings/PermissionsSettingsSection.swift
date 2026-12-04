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
                    PermissionHelpDisclosure(state: state, act: act)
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
        let card = RoundedRectangle(cornerRadius: 14)
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                PermissionRowContent(state: state, kind: .accessibility, isSetup: true, act: act)
                    .padding(14)
                Divider().padding(.leading, 56)
                PermissionRowContent(state: state, kind: .automation, isSetup: true, act: act)
                    .padding(14)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: card)
            .overlay {
                card.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.38 : 0.12))
                    .allowsHitTesting(false)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let permission = state.permission, permission != .allGranted {
                    PermissionHelpDisclosure(state: state, act: act)
                        .font(.callout)
                } else {
                    Spacer(minLength: 0)
                }
                PermissionRefreshButton(state: state, act: act)
                    .fixedSize()
            }
            .padding(.horizontal, 4)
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
        .foregroundStyle(
            state.refreshStatus == .refreshing
                ? AnyShapeStyle(.secondary)
                : AnyShapeStyle(Color(nsColor: FolderitPalette.accentText))
        )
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
            if isSetup {
                let accent = Color(nsColor: FolderitPalette.accent)
                Image(systemName: isAccessibility ? "accessibility" : "folder")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 32, height: 32)
                    .foregroundStyle(accent)
                    .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            }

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

            Spacer(minLength: isSetup ? 0 : 12)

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
                        .buttonStyle(GuidePrimaryButtonStyle())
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

    private func finderButton(_ title: String, action: SettingsAction) -> some View {
        Button(title) { act(action) }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("settings.automation")
    }
}

private struct PermissionHelpDisclosure: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void

    var body: some View {
        let title = state.language.text("settings.permissionHelp")
        VStack(alignment: .leading, spacing: 6) {
            Button {
                state.showsHelp.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: state.showsHelp ? "chevron.down" : "chevron.forward")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                        .accessibilityHidden(true)
                    Text(title)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(state.showsHelp ? .isSelected : [])
            .accessibilityIdentifier("settings.permissionHelp")

            if state.showsHelp {
                PermissionHelpContent(state: state, act: act)
            }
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
