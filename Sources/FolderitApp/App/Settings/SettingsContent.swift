import FolderitDomain
import FolderitServices
import SwiftUI

struct SettingsContent: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    private var stateAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.20) }

    private var isSetup: Bool { state.page == .onboarding }
    private var language: FolderitLanguage { state.language }
    private var canTry: Bool { state.permission?.accessibilityGranted == true }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: isSetup ? 24 : 20) {
                        if isSetup {
                            SetupMasthead(
                                mode: state.trialMode,
                                playback: state.guidePlayback,
                                glassTransparency: state.glassTransparency,
                                language: language
                            )
                                .id("top")
                        } else {
                            settingsHeading
                                .id("top")
                            generalSection
                            appearanceSection
                        }
                        permissionSection
                            .id("permissions")
                        if !isSetup {
                            softwareUpdateSection
                            aboutSection
                        }
                    }
                    .frame(maxWidth: isSetup ? 760 : 670)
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

            footer
                .background(.bar)
                .overlay(alignment: .top) {
                    if contrast == .increased { Divider() }
                }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .animation(stateAnimation, value: state.permission)
        .animation(stateAnimation, value: state.showsHelp)
        .animation(stateAnimation, value: state.loginItemRequiresApproval)
        .animation(stateAnimation, value: state.page)
        .task(id: state.refreshStatus) {
            guard state.refreshStatus == .checked else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            state.clearRefreshFeedback()
        }
    }

    private var settingsHeading: some View {
        HStack(spacing: 12) {
            FolderitMark()
                .frame(width: 47, height: 47)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("Folderit")
                    .font(.system(size: 25, weight: .semibold))
                capabilityStatus
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var capabilityStatus: some View {
        switch state.capabilityStatus {
        case .checking:
            Text(language.text("settings.checkingPermissions"))
                .font(.callout)
                .foregroundStyle(.secondary)
        case .needsAccessibility:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(nsColor: FolderitPalette.disabledLabel))
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text(language.text("settings.accessibilityNeeded"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("settings.capability.permissionRequired")
        case .available(let navigation):
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    StatusBadge(title: navigation == .enabled ? language.text("settings.capabilityOn") : language.text("settings.capabilityOff"),
                                symbol: "circle.fill", isEnabled: navigation == .enabled)
                        .accessibilityIdentifier("settings.capability.navigation")
                    StatusBadge(title: language.text("settings.searchOn"), symbol: "circle.fill")
                        .accessibilityIdentifier("settings.capability.search")
                }
                let explanation: String? = switch navigation {
                case .enabled: nil
                case .switchedOff: language.text("settings.enableInGeneral")
                case .finderUnavailable: language.text("settings.connectForNavigation")
                }
                if let explanation {
                    Text(explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle(language.text("settings.general"))
            VStack(spacing: 0) {
                HStack {
                    Text(language.text("settings.language")).fontWeight(.medium)
                    Spacer()
                    Picker(language.text("settings.language"), selection: Binding(
                        get: { state.languageSelection }, set: { act(.setLanguage($0)) }
                    )) {
                        ForEach(FolderitLanguage.allCases, id: \.self) { option in
                            Text(option.optionTitle(in: language)).tag(option)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("settings.language")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                preferenceToggle(
                    language.text("settings.autoNavigate"), detail: language.text("settings.autoNavigateDetail"),
                    isOn: Binding(get: { state.automaticNavigation }, set: { act(.setAutomaticNavigation($0)) })
                )
                .accessibilityHint(language.text("settings.autoNavigateHint"))
                .accessibilityIdentifier("settings.automaticNavigation")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                HStack {
                    Text(language.text("settings.overlayPosition")).fontWeight(.medium)
                    Spacer()
                    Picker(language.text("settings.overlayPosition"), selection: Binding(
                        get: { state.searchOverlayPosition }, set: { act(.setSearchOverlayPosition($0)) }
                    )) {
                        Text(language.text("settings.vertical")).tag(SearchOverlayPosition.vertical)
                        Text(language.text("settings.horizontal")).tag(SearchOverlayPosition.horizontal)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .accessibilityIdentifier("settings.searchOverlayPosition")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                preferenceToggle(
                    language.text("settings.echo"), detail: language.text("settings.echoDetail"),
                    isOn: Binding(get: { state.showsAutoNavigationEcho }, set: { act(.setAutoNavigationEcho($0)) })
                )
                .disabled(!state.automaticNavigation)
                .opacity(state.automaticNavigation ? 1 : 0.55)
                .accessibilityIdentifier("settings.autoNavigationEcho")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                preferenceToggle(
                    language.text("settings.doubleOption"), detail: language.text("settings.doubleOptionDetail"),
                    isOn: Binding(get: { state.doubleTapOptionEnabled }, set: { act(.setDoubleTapOption($0)) })
                )
                .accessibilityIdentifier("settings.doubleTapOption")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                preferenceToggle(
                    language.text("settings.finderTypeSearch"), detail: state.finderTypeSearchProblem,
                    isOn: Binding(get: { state.finderTypeSearchEnabled }, set: { act(.setFinderTypeSearch($0)) })
                )
                .accessibilityHint(language.text("settings.finderTypeSearchHint"))
                .accessibilityIdentifier("settings.finderTypeSearch")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                VStack(alignment: .leading, spacing: 8) {
                    preferenceToggle(
                        language.text("settings.launchAtLogin"), isOn: Binding(get: { state.loginItemEnabled }, set: { act(.setLoginItem($0)) }),
                        pending: state.loginItemRequiresApproval
                    )
                    .accessibilityIdentifier("settings.loginItem")
                    if state.loginItemRequiresApproval {
                        HStack {
                            Text(language.text("settings.loginApproval"))
                            Button(language.text("settings.openLoginItems")) { act(.openLoginItems) }
                                .buttonStyle(.link)
                        }
                        .font(.callout)
                    }
                    if let detail = state.loginItemErrorDetail {
                        Text(language.text("settings.loginError", detail))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                preferenceToggle(
                    language.text("settings.menuBarIcon"), detail: language.text("settings.menuBarIconDetail"),
                    isOn: Binding(get: { state.showsMenuBarIcon }, set: { act(.setMenuBarIcon($0)) })
                )
                .accessibilityHint(language.text("settings.menuBarIconHint"))
                .accessibilityIdentifier("settings.menuBarIcon")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            .background(rowSurface)
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle(language.text("settings.appearanceSection"))
            VStack(spacing: 0) {
                HStack {
                    Text(language.text("settings.appearance")).fontWeight(.medium)
                    Spacer()
                    Picker(language.text("settings.appearance"), selection: Binding(get: { state.appearance }, set: { act(.setAppearance($0)) })) {
                        ForEach(FolderitAppearance.allCases) { option in
                            Text(language.text(option == .system ? "settings.appearanceSystem" : (option == .light ? "settings.appearanceLight" : "settings.appearanceDark"))).tag(option)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .accessibilityIdentifier("settings.appearance")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                HStack(spacing: 12) {
                    Text(language.text("settings.glassTransparency")).fontWeight(.medium)
                    Spacer()
                    Text(transparencyValueLabel)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(get: { state.glassTransparency }, set: { act(.setGlassTransparency($0)) }),
                        in: 0...1
                    )
                    .frame(width: 170)
                    .tint(Color(nsColor: FolderitPalette.accent))
                    .disabled(reduceTransparency)
                    .accessibilityLabel(language.text("settings.glassTransparency"))
                    .accessibilityValue(transparencyValueLabel)
                    .accessibilityIdentifier("settings.glassTransparency")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                HStack {
                    Text(language.text("settings.horizontalPlacement")).fontWeight(.medium)
                    Spacer()
                    Picker(
                        language.text("settings.horizontalPlacement"),
                        selection: Binding(
                            get: { state.horizontalPlacement },
                            set: { act(.setHorizontalPlacement($0)) }
                        )
                    ) {
                        ForEach(OverlayHorizontalPlacement.allCases) { option in
                            Text(language.text(option == .leading ? "settings.leading" : "settings.centered")).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 140)
                    .accessibilityIdentifier("settings.horizontalPlacement")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            .background(rowSurface)
        }
    }

    private var transparencyValueLabel: String {
        if reduceTransparency { return language.text("settings.reduceTransparency") }
        if state.glassTransparency <= 0.02 { return language.text("settings.opaque") }
        return "\(Int((state.glassTransparency * 100).rounded()))%"
    }

    private func preferenceToggle(
        _ title: String, detail: String? = nil, isOn: Binding<Bool>, pending: Bool = false
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).fontWeight(.medium)
                    if let detail {
                        Text(detail)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if pending {
                    Text(language.text("settings.pending"))
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
        }
        .toggleStyle(.switch)
        .tint(Color(nsColor: FolderitPalette.accent))
        .accessibilityLabel(title)
    }

    private var settingsDivider: some View { Divider().padding(.leading, 14) }

    private var softwareUpdateSection: some View {
        let update = state.softwareUpdate
        let canCheck = update != .unavailable
        return VStack(alignment: .leading, spacing: 9) {
            sectionTitle(language.text("settings.updates"))
            VStack(spacing: 0) {
                preferenceToggle(
                    language.text("settings.autoUpdates"),
                    isOn: Binding(
                        get: { state.automaticallyCheckForUpdates },
                        set: { act(.setAutomaticUpdateChecks($0)) }
                    )
                )
                .accessibilityIdentifier("settings.update.automatic")
                .disabled(!canCheck)
                .opacity(canCheck ? 1 : 0.6)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                HStack(spacing: 12) {
                    softwareUpdateFeedback
                    Spacer(minLength: 0)
                    Button(language.text("settings.checkUpdates")) { act(.checkForUpdates) }
                        .secondaryGlassButton()
                        .disabled(!canCheck || update.isInProgress)
                        .accessibilityIdentifier("settings.update.check")
                    if case .available = update {
                        Button(language.text("settings.installUpdate")) { act(.installUpdate) }
                            .primaryGlassButton()
                            .accessibilityIdentifier("settings.update.install")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            .background(rowSurface)
        }
    }

    @ViewBuilder
    private var softwareUpdateFeedback: some View {
        let update = state.softwareUpdate
        let message: String? = switch update {
        case .unavailable: language.text("settings.updateUnavailable")
        case .idle: nil
        case .checking: language.text("settings.updateChecking")
        case .current: language.text("settings.updateCurrent")
        case .available(let version, let build): language.text("settings.updateAvailable", version, build)
        case .downloading: language.text("settings.updateDownloading")
        case .installing: language.text("settings.updateInstalling")
        case .failed(let reason): reason
        }

        if let message {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                if update.isInProgress && !reduceMotion {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                }
                Text(message)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.update.status")
            }
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle(language.text("settings.about"))
            HStack(spacing: 12) {
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
                    LabeledContent(language.text("settings.version"), value: build.map { "\(version) (\($0))" } ?? version)
                        .fixedSize()
                        .accessibilityIdentifier("settings.about.version")
                }
                Spacer()
                Button(language.text("menu.guide")) { act(.openGuide) }
                    .accessibilityIdentifier("settings.about.guide")
                Link(language.text("settings.projectHome"), destination: URL(string: "https://github.com/Lcc1ccl/Folderit")!)
                    .accessibilityIdentifier("settings.about.project")
            }
            .buttonStyle(.link)
            .padding(14)
            .background(rowSurface)
        }
    }

    private var permissionSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                sectionTitle(language.text("settings.permissions"))
                Spacer()
                Button {
                    act(.refresh)
                } label: {
                    Label(refreshTitle, systemImage: "arrow.clockwise")
                        .foregroundStyle(state.refreshStatus == .refreshing ? Color.secondary : Color(nsColor: FolderitPalette.accent))
                }
                .buttonStyle(.link)
                .disabled(state.refreshStatus == .refreshing || state.isRequestingFinder)
                .accessibilityLabel(language.text("settings.recheckPermissions"))
                .accessibilityValue(refreshTitle)
                .accessibilityIdentifier("settings.refresh")
            }
            VStack(spacing: 0) {
                permissionRow(.accessibility)
                Divider().padding(.leading, 57)
                permissionRow(.automation)
            }
            .background(rowSurface)
            if let permission = state.permission, permission != .allGranted {
                DisclosureGroup(language.text("settings.permissionHelp"), isExpanded: $state.showsHelp) {
                    permissionHelp
                }
                .font(.callout)
                .padding(.top, 2)
            }
        }
    }

    private var refreshTitle: String {
        switch state.refreshStatus {
        case .idle: language.text("settings.recheck")
        case .refreshing: language.text("settings.rechecking")
        case .checked: language.text("settings.rechecked")
        }
    }

    private func permissionRow(_ kind: PermissionKind) -> some View {
        let accessibility = kind == .accessibility
        let title = accessibility ? language.text("settings.accessibility") : language.text("settings.finderAutomation")
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: accessibility ? "accessibility" : "macwindow.on.rectangle")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(title).fontWeight(.semibold)
                    if !accessibility {
                        Text(language.text("settings.optional")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(permissionDetail(kind))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            permissionControl(kind)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .accessibilityElement(children: .contain)
    }

    private func permissionDetail(_ kind: PermissionKind) -> String {
        if kind == .accessibility { return language.text("settings.accessibilityDetail") }
        switch state.permissions?.finderAutomation {
        case .denied: return language.text("settings.finderDenied")
        case .finderNotRunning: return language.text("settings.finderNotRunning")
        case .unavailable(let code):
            return code.map { language.text("settings.finderPermissionError", $0) } ?? language.text("settings.finderPermissionUnknown")
        default: return language.text("settings.finderAutomationDetail")
        }
    }

    @ViewBuilder
    private func permissionControl(_ kind: PermissionKind) -> some View {
        if let permissions = state.permissions {
            let allowed =
                kind == .accessibility ? permissions.accessibilityGranted : permissions.finderAutomation == .granted
            if allowed {
                StatusBadge(title: language.text("settings.permissionAllowed"), symbol: "checkmark.circle.fill")
            } else if kind == .accessibility {
                let openSettings = state.usesAccessibilitySettings
                let button = Button(openSettings ? language.text("settings.openSettings") : language.text("settings.enableAccessibility")) {
                    act(openSettings ? .systemSettings(.accessibility) : .request(.accessibility))
                }
                .accessibilityIdentifier("settings.accessibility")
                if isSetup {
                    button.primaryGlassButton()
                        .keyboardShortcut(.defaultAction)
                } else {
                    button.secondaryGlassButton()
                }
            } else if state.isRequestingFinder {
                Text(language.text("settings.waitingPermission")).font(.callout).foregroundStyle(.secondary)
            } else {
                switch permissions.finderAutomation {
                case .granted: EmptyView()
                case .needsConsent: finderButton(language.text("settings.connectFinder"), action: .request(.automation))
                case .denied, .unavailable: finderButton(language.text("settings.openSettings"), action: .systemSettings(.automation))
                case .finderNotRunning: finderButton(language.text("settings.openFinder"), action: .openFinder)
                }
            }
        } else {
            Text(language.text("settings.permissionChecking")).font(.callout).foregroundStyle(.secondary)
        }
    }

    private func finderButton(_ title: String, action: SettingsAction) -> some View {
        Button(title) { act(action) }
            .secondaryGlassButton()
            .accessibilityIdentifier("settings.automation")
    }

    private var permissionHelp: some View {
        VStack(alignment: .leading, spacing: 10) {
            if state.permission?.accessibilityGranted == false {
                Text(language.text("settings.accessibilityHelp", PermissionGuidanceCatalog.privacyPaneName(in: language),
                                   PermissionGuidanceCatalog.accessibilityPaneName(in: language)))
                HStack(spacing: 14) {
                    Button(language.text("permissions.openAccessibility")) { act(.systemSettings(.accessibility)) }
                    Button(language.text("settings.revealInFinder")) { act(.revealApp) }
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
        .buttonStyle(.link)
        .tint(Color(nsColor: FolderitPalette.accent))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if isSetup {
                Button {
                    act(.openSettings)
                } label: {
                    Label(language.text("settings.openSettings"), systemImage: "gearshape")
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(",", modifiers: .command)
                .help(language.text("settings.openSettingsHelp"))
                .accessibilityIdentifier("settings.openSettings")
            }
            Spacer(minLength: 0)
            Button(isSetup && !canTry ? language.text("settings.setUpLater") : language.text("settings.done")) { act(.close) }
                .secondaryGlassButton()
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("settings.close")
            if canTry {
                Button(language.text("settings.tryPanel")) { act(.tryPanel) }
                    .primaryGlassButton()
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("settings.tryPanel")
            }
        }
        .controlSize(.large)
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var rowSurface: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                }
            }
    }
}

private extension View {
    @ViewBuilder
    func primaryGlassButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent)
                .tint(Color(nsColor: FolderitPalette.accent))
        } else {
            buttonStyle(PrimarySettingsButton())
        }
    }

    @ViewBuilder
    func secondaryGlassButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}

private struct PrimarySettingsButton: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var size

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let fill = scheme == .dark ? Color(nsColor: FolderitPalette.accent) : Color(red: 61 / 255, green: 80 / 255, blue: 181 / 255)
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Color(nsColor: FolderitPalette.onAccent))
            .padding(.horizontal, 13)
            .frame(minHeight: size == .large ? 30 : 27)
            .background {
                shape.fill(fill)
                    .overlay { shape.fill(Color.black.opacity(configuration.isPressed ? 0.12 : 0)) }
            }
            .overlay {
                if isFocused {
                    shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                        .padding(-3)
                }
            }
            .opacity(isEnabled ? 1 : 0.45)
    }
}
