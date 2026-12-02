import FolderitDomain
import FolderitServices
import SwiftUI

struct SettingsContent: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var stateAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.20) }

    private var isSetup: Bool { state.page == .onboarding }
    private var canTry: Bool { state.permission?.accessibilityGranted == true }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: isSetup ? 24 : 20) {
                        if isSetup {
                            SetupMasthead(mode: state.trialMode, playback: state.guidePlayback)
                                .id("top")
                        } else {
                            settingsHeading
                                .id("top")
                            generalSection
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

            Divider()
            footer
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
            Text("正在检查系统权限…")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .needsAccessibility:
            HStack(spacing: 6) {
                Circle()
                    .fill(Color(nsColor: FolderitPalette.disabledLabel))
                    .frame(width: 7, height: 7)
                    .accessibilityHidden(true)
                Text("允许辅助功能后即可使用")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("settings.capability.permissionRequired")
        case .available(let navigation):
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    StatusBadge(title: navigation == .enabled ? "自动定位已启用" : "自动定位未启用",
                                symbol: "circle.fill", isEnabled: navigation == .enabled)
                        .accessibilityIdentifier("settings.capability.navigation")
                    StatusBadge(title: "文件搜索已启用", symbol: "circle.fill")
                        .accessibilityIdentifier("settings.capability.search")
                }
                let explanation: String? = switch navigation {
                case .enabled: nil
                case .switchedOff: "可在「通用」中开启自动定位。"
                case .finderUnavailable: "连接 Finder 后可自动定位。"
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
            sectionTitle("通用")
            VStack(spacing: 0) {
                preferenceToggle(
                    "自动定位到 Finder 目录", detail: "对话框打开时定位一次。关闭后，仍可手动搜索。",
                    isOn: Binding(get: { state.automaticNavigation }, set: { act(.setAutomaticNavigation($0)) })
                )
                .accessibilityHint("关闭后仍可使用文件搜索。")
                .accessibilityIdentifier("settings.automaticNavigation")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                HStack {
                    Text("窗口跟随位置").fontWeight(.medium)
                    Spacer()
                    Picker("窗口跟随位置", selection: Binding(
                        get: { state.searchOverlayPosition }, set: { act(.setSearchOverlayPosition($0)) }
                    )) {
                        Text("纵向（上下）").tag(SearchOverlayPosition.vertical)
                        Text("横向（左右）").tag(SearchOverlayPosition.horizontal)
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .accessibilityIdentifier("settings.searchOverlayPosition")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                VStack(alignment: .leading, spacing: 8) {
                    preferenceToggle(
                        "登录时启动", isOn: Binding(get: { state.loginItemEnabled }, set: { act(.setLoginItem($0)) }),
                        pending: state.loginItemRequiresApproval
                    )
                    .accessibilityIdentifier("settings.loginItem")
                    if state.loginItemRequiresApproval {
                        HStack {
                            Text("需要在系统设置中批准。")
                            Button("打开登录项设置") { act(.openLoginItems) }
                                .buttonStyle(.link)
                        }
                        .font(.callout)
                    }
                    if let message = state.loginItemMessage {
                        Text(message)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                preferenceToggle(
                    "显示菜单栏图标", detail: "隐藏后，可从 Finder 或 Spotlight 打开 Folderit 设置。",
                    isOn: Binding(get: { state.showsMenuBarIcon }, set: { act(.setMenuBarIcon($0)) })
                )
                .accessibilityHint("隐藏后打开 Folderit 即可回到设置。")
                .accessibilityIdentifier("settings.menuBarIcon")
                .padding(.horizontal, 14)
                .padding(.vertical, 11)

                settingsDivider
                HStack {
                    Text("外观").fontWeight(.medium)
                    Spacer()
                    Picker("外观", selection: Binding(get: { state.appearance }, set: { act(.setAppearance($0)) })) {
                        ForEach(FolderitAppearance.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(width: 120)
                    .accessibilityIdentifier("settings.appearance")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            .background(rowSurface)
        }
    }

    private func preferenceToggle(
        _ title: String, detail: String? = nil, isOn: Binding<Bool>, pending: Bool = false
    ) -> some View {
        let green = Color(nsColor: FolderitPalette.enabledLabel)
        let enabled = isOn.wrappedValue
        let status =
            switch (pending, enabled) {
            case (true, _): "待批准"
            case (false, true): "开启"
            case (false, false): "关闭"
            }
        return Toggle(isOn: isOn) {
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
                Text(status)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(enabled && !pending ? green : .secondary)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
        }
        .toggleStyle(SettingsSwitch())
        .accessibilityLabel(title)
    }

    private var settingsDivider: some View { Divider().padding(.leading, 14) }

    private var softwareUpdateSection: some View {
        let update = state.softwareUpdate
        let canCheck = update != .unavailable
        return VStack(alignment: .leading, spacing: 9) {
            sectionTitle("软件更新")
            VStack(spacing: 0) {
                preferenceToggle(
                    "自动检查更新",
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
                    Button("检查更新…") { act(.checkForUpdates) }
                        .buttonStyle(.bordered)
                        .disabled(!canCheck || update.isInProgress)
                        .accessibilityIdentifier("settings.update.check")
                    if case .available = update {
                        Button("安装并重启") { act(.installUpdate) }
                            .buttonStyle(PrimarySettingsButton())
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
        case .unavailable: "当前安装无法使用应用内更新。"
        case .idle: nil
        case .checking: "正在检查更新…"
        case .current: "已是最新版本"
        case .available(let version, let build): "版本 \(version)（构建 \(build)）可用"
        case .downloading: "正在下载更新…"
        case .installing: "正在安装更新…"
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
            sectionTitle("关于 Folderit")
            HStack(spacing: 12) {
                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                    let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
                    LabeledContent("版本", value: build.map { "\(version) (\($0))" } ?? version)
                        .fixedSize()
                        .accessibilityIdentifier("settings.about.version")
                }
                Spacer()
                Button("使用指南…") { act(.openGuide) }
                    .accessibilityIdentifier("settings.about.guide")
                Link("项目主页", destination: URL(string: "https://github.com/Lcc1ccl/Folderit")!)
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
                sectionTitle("系统权限")
                Spacer()
                Button {
                    act(.refresh)
                } label: {
                    Label(refreshTitle, systemImage: "arrow.clockwise")
                        .foregroundStyle(state.refreshStatus == .refreshing ? Color.secondary : Color(nsColor: FolderitPalette.accent))
                }
                .buttonStyle(.link)
                .disabled(state.refreshStatus == .refreshing || state.isRequestingFinder)
                .accessibilityLabel("重新检查权限")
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
                DisclosureGroup("授权遇到问题？", isExpanded: $state.showsHelp) {
                    permissionHelp
                }
                .font(.callout)
                .padding(.top, 2)
            }
        }
    }

    private var refreshTitle: String {
        switch state.refreshStatus {
        case .idle: "重新检查"
        case .refreshing: "正在检查…"
        case .checked: "已重新检查"
        }
    }

    private func permissionRow(_ kind: PermissionKind) -> some View {
        let accessibility = kind == .accessibility
        let title = accessibility ? "辅助功能" : "Finder 自动化"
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
                        Text("可选").font(.caption).foregroundStyle(.secondary)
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
        if kind == .accessibility { return "识别打开与保存面板，并在其中切换目录。" }
        switch state.permissions?.finderAutomation {
        case .denied: return "Finder 访问已关闭，可在系统设置中允许。"
        case .finderNotRunning: return "Finder 未运行。打开后会自动检查。"
        case .unavailable(let code):
            return code.map { "无法检查 Finder 授权（错误码 \($0)）。" } ?? "暂时无法确认 Finder 授权。"
        default: return "读取已打开的目录。跳过后仍可搜索本机文件。"
        }
    }

    @ViewBuilder
    private func permissionControl(_ kind: PermissionKind) -> some View {
        if let permissions = state.permissions {
            let allowed =
                kind == .accessibility ? permissions.accessibilityGranted : permissions.finderAutomation == .granted
            if allowed {
                StatusBadge(title: "已允许", symbol: "checkmark.circle.fill")
            } else if kind == .accessibility {
                let openSettings = state.usesAccessibilitySettings
                let button = Button(openSettings ? "打开系统设置…" : "开启辅助功能…") {
                    act(openSettings ? .systemSettings(.accessibility) : .request(.accessibility))
                }
                .accessibilityIdentifier("settings.accessibility")
                if isSetup {
                    button.buttonStyle(PrimarySettingsButton())
                        .keyboardShortcut(.defaultAction)
                } else {
                    button.buttonStyle(.bordered)
                }
            } else if state.isRequestingFinder {
                Text("等待授权…").font(.callout).foregroundStyle(.secondary)
            } else {
                switch permissions.finderAutomation {
                case .granted: EmptyView()
                case .needsConsent: finderButton("连接 Finder…", action: .request(.automation))
                case .denied, .unavailable: finderButton("打开系统设置…", action: .systemSettings(.automation))
                case .finderNotRunning: finderButton("打开 Finder", action: .openFinder)
                }
            }
        } else {
            Text("检查中…").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func finderButton(_ title: String, action: SettingsAction) -> some View {
        Button(title) { act(action) }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("settings.automation")
    }

    private var permissionHelp: some View {
        VStack(alignment: .leading, spacing: 10) {
            if state.permission?.accessibilityGranted == false {
                Text(
                    "在“\(PermissionGuidanceCatalog.privacyPaneName)”的“\(PermissionGuidanceCatalog.accessibilityPaneName)”中打开 Folderit。若列表中没有它，用加号添加当前运行的应用。授权后这里会自动更新。"
                )
                HStack(spacing: 14) {
                    Button("打开辅助功能设置") { act(.systemSettings(.accessibility)) }
                    Button("在 Finder 中显示应用") { act(.revealApp) }
                }
            }
            switch state.permissions?.finderAutomation {
            case .needsConsent:
                Text("点“连接 Finder”，在 macOS 提示中点“允许”。")
            case .denied, .unavailable:
                Text("在系统设置的“自动化”中展开 Folderit，再打开 Finder。")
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
                    Label("打开设置…", systemImage: "gearshape")
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(",", modifiers: .command)
                .help("也可从菜单栏的 Folderit 返回设置")
                .accessibilityIdentifier("settings.openSettings")
            }
            Spacer(minLength: 0)
            Button(isSetup && !canTry ? "稍后设置" : "完成") { act(.close) }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("settings.close")
            if canTry {
                Button("打开试用面板") { act(.tryPanel) }
                    .buttonStyle(PrimarySettingsButton())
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
        RoundedRectangle(cornerRadius: 12)
            .fill(Color(nsColor: .controlBackgroundColor))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                }
            }
    }
}

private struct SettingsSwitch: ToggleStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let track = configuration.isOn ? Color(nsColor: FolderitPalette.enabledLabel) : Color.secondary.opacity(0.32)
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 9) {
                configuration.label
                Capsule()
                    .fill(track)
                    .frame(width: 42, height: 22)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle()
                            .fill(configuration.isOn && scheme == .dark ? Color.black.opacity(0.82) : .white)
                            .frame(width: 16, height: 16)
                            .padding(.horizontal, 3)
                    }
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

private struct PrimarySettingsButton: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isFocused) private var isFocused
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var size

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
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
