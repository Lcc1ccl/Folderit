import FolderitDomain
import FolderitServices
import SwiftUI

struct SettingsContent: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var windowActivity

    private var stateAnimation: Animation? { reduceMotion ? nil : .easeOut(duration: 0.20) }

    private var isSetup: Bool { state.page == .onboarding }
    private var canTry: Bool { state.permission?.accessibilityGranted == true }
    private var primaryButtonText: Color {
        windowActivity == .inactive ? .primary : Color(nsColor: FolderitPalette.onAccent)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if isSetup {
                            SetupMasthead(mode: state.trialMode, playback: state.guidePlayback)
                        } else {
                            settingsHeading
                            navigationPreference
                        }
                        permissionSection
                            .id("permissions")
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
            VStack(alignment: .leading, spacing: 3) {
                Text("Folderit")
                    .font(.system(size: 25, weight: .semibold))
                Text(statusDescription)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }

    private var statusDescription: String {
        guard let permission = state.permission else { return "正在检查系统权限…" }
        switch permission {
        case .allGranted where state.automaticNavigation: return "自动定位与搜索均可使用"
        case .allGranted: return "手动搜索已就绪，自动定位已关闭"
        case .automationMissing where !state.automaticNavigation: return "手动搜索已就绪，自动定位已关闭"
        case .automationMissing: return "搜索可用，连接 Finder 后可自动定位"
        case .bothMissing, .accessibilityMissing: return "允许辅助功能后即可使用"
        }
    }

    private var navigationPreference: some View {
        VStack(alignment: .leading, spacing: 9) {
            sectionTitle("通用")
            VStack(spacing: 0) {
                Toggle(
                    isOn: Binding(
                        get: { state.automaticNavigation },
                        set: { act(.setAutomaticNavigation($0)) })
                ) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("自动定位到 Finder 目录").fontWeight(.medium)
                        Text("对话框打开时定位一次。关闭后，仍可手动搜索。")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityLabel("自动定位到 Finder 目录")
                .accessibilityHint("关闭后仍可使用文件搜索。")
                .accessibilityIdentifier("settings.automaticNavigation")
                .padding(14)
                Divider().padding(.leading, 14)
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(
                        isOn: Binding(
                            get: { state.loginItemEnabled },
                            set: { act(.setLoginItem($0)) })
                    ) {
                        Text("登录时启动").frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityLabel("登录时启动")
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
                .padding(14)
            }
            .toggleStyle(.switch)
            .background(rowSurface)
            .tint(Color(nsColor: FolderitPalette.accent))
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
                .disabled(state.refreshStatus == .refreshing)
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
        let allowed =
            accessibility
            ? state.permission?.accessibilityGranted
            : state.permission?.automationGranted
        let hasRequested = state.requested.contains(kind)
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
                Text(
                    accessibility
                        ? "识别打开与保存面板，并在其中切换目录。"
                        : "读取已打开的目录。跳过后仍可搜索本机文件。"
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if allowed == true {
                Label("已允许", systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
                    .transition(reduceMotion ? .identity : .opacity)
            } else if allowed == nil {
                Text("检查中…").font(.callout).foregroundStyle(.secondary)
            } else {
                let label = hasRequested ? "前往设置…" : (accessibility ? "开启辅助功能…" : "连接 Finder…")
                let primaryAction = isSetup && accessibility
                let button = Button {
                    act(hasRequested ? .systemSettings(kind) : .request(kind))
                } label: {
                    Text(label).foregroundStyle(primaryAction ? primaryButtonText : .primary)
                }
                .accessibilityLabel(hasRequested ? "前往系统设置管理\(title)" : label)
                .accessibilityIdentifier("settings.\(kind.rawValue)")
                if primaryAction {
                    button.buttonStyle(.borderedProminent)
                        .tint(Color(nsColor: FolderitPalette.accent))
                        .keyboardShortcut(.defaultAction)
                } else {
                    button.buttonStyle(.bordered)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .accessibilityElement(children: .contain)
    }

    private var permissionHelp: some View {
        VStack(alignment: .leading, spacing: 10) {
            if state.permission?.accessibilityGranted == false {
                Text(
                    "在“\(PermissionGuidanceCatalog.privacyPaneName)”的“\(PermissionGuidanceCatalog.accessibilityPaneName)”中打开 Folderit。若列表中没有它，点加号添加当前运行的应用。"
                )
                HStack(spacing: 14) {
                    Button("打开辅助功能设置") { act(.systemSettings(.accessibility)) }
                    Button("在 Finder 中显示应用") { act(.revealApp) }
                }
            }
            if state.permission?.automationGranted == false {
                Text("在系统设置的“自动化”中展开 Folderit，打开 Finder。如果列表中没有 Folderit，先打开 Finder，再请求访问。")
                if state.requested.contains(.automation) {
                    Button("再次请求 Finder 访问") { act(.request(.automation)) }
                }
                Button(PermissionGuidanceCatalog.guidance(for: .automation).settingsButtonTitle) {
                    act(.systemSettings(.automation))
                }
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
            } else if canTry {
                Text("可自由浏览，选中文件后只会结束试用。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("从菜单栏可随时返回设置", systemImage: "menubar.rectangle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button(isSetup && !canTry ? "稍后设置" : "完成") { act(.close) }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("settings.close")
            if canTry {
                Button { act(.tryPanel) } label: {
                    Text("打开试用面板").foregroundStyle(primaryButtonText)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(nsColor: FolderitPalette.accent))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("settings.tryPanel")
                .help("可自由浏览，选中文件后只会结束试用。")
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
