import AppKit
import FolderitDomain
import FolderitServices
import Observation
import SwiftUI

enum SettingsPage {
    case onboarding
    case settings

    var title: String {
        switch self {
        case .onboarding: "Folderit 使用引导"
        case .settings: "Folderit 设置"
        }
    }

    var initialSize: CGSize {
        switch self {
        case .onboarding: CGSize(width: 760, height: 530)
        case .settings: CGSize(width: 604, height: 504)
        }
    }

    var frameName: String {
        self == .onboarding ? "FolderitGuideWindow" : "FolderitSettingsWindow"
    }
}

@MainActor
@Observable
final class SettingsWindowState {
    enum RefreshStatus {
        case idle
        case refreshing
        case checked
    }

    var page: SettingsPage = .onboarding
    private(set) var permission: PermissionState?
    private(set) var automaticNavigation = true
    var loginItemEnabled = false
    var loginItemRequiresApproval = false
    var loginItemMessage: String?
    private(set) var refreshStatus: RefreshStatus = .idle
    private(set) var requested = Set<PermissionKind>()
    var showsHelp = false
    let guidePlayback = GuidePlayback()

    var trialMode: SetupMasthead.Mode {
        guard let permission, permission.accessibilityGranted else { return .setup }
        return permission.automationGranted && automaticNavigation ? .navigation : .search
    }

    func update(permission: PermissionState, automaticNavigation: Bool) {
        self.permission = permission
        self.automaticNavigation = automaticNavigation
        if permission.accessibilityGranted { requested.remove(.accessibility) }
        if permission.automationGranted { requested.remove(.automation) }
        if refreshStatus == .refreshing { refreshStatus = .checked }
    }

    func beginRefresh() { refreshStatus = .refreshing }
    func clearRefreshFeedback() {
        if refreshStatus == .checked { refreshStatus = .idle }
    }
    func didRequest(_ kind: PermissionKind) { requested.insert(kind) }

    func present(_ page: SettingsPage) {
        self.page = page
        refreshStatus = .idle
        showsHelp = false
    }
}

enum SettingsAction {
    case openSettings
    case request(PermissionKind)
    case systemSettings(PermissionKind)
    case refresh
    case setAutomaticNavigation(Bool)
    case setLoginItem(Bool)
    case openLoginItems
    case tryPanel
    case revealApp
    case close
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    var onOpenSettings: (() -> Void)?
    var onRequestPermission: ((PermissionKind) -> Bool)?
    var onOpenSystemSettings: ((PermissionKind) -> Void)?
    var onRefresh: (() -> Void)?
    var onSetAutomaticNavigation: ((Bool) -> Void)?
    var onSetLoginItem: ((Bool) -> Void)?
    var onOpenLoginItems: (() -> Void)?
    var onFinishOnboarding: (() -> Void)?
    var onTryPanel: (() -> Void)?
    var onRevealApp: (() -> Void)?

    private let state = SettingsWindowState()

    init() {
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    func showOnboarding() { present(.onboarding) }
    func showSettings() { present(.settings) }

    func update(permission: PermissionState, automaticNavigation: Bool) {
        state.update(permission: permission, automaticNavigation: automaticNavigation)
    }

    func updateLoginItem(enabled: Bool, requiresApproval: Bool, message: String?) {
        state.loginItemEnabled = enabled
        state.loginItemRequiresApproval = requiresApproval
        state.loginItemMessage = message
    }

    private func present(_ page: SettingsPage) {
        let previousPage = state.page
        let wasLoaded = window != nil
        if previousPage != page || window?.isVisible != true { state.present(page) }
        if !wasLoaded {
            let panel = NSWindow(
                contentRect: NSRect(origin: .zero, size: page.initialSize),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            panel.isReleasedWhenClosed = false
            panel.contentMinSize = CGSize(width: 510, height: 350)
            panel.titlebarSeparatorStyle = .none
            panel.delegate = self
            let content = NSHostingView(
                rootView: SettingsContent(state: state) { [weak self] in
                    self?.perform($0)
                })
            content.sizingOptions = []
            panel.contentView = content
            self.window = panel
        }
        guard let window else { return }
        if !wasLoaded || previousPage != page {
            if wasLoaded { window.saveFrame(usingName: previousPage.frameName) }
            window.setFrameAutosaveName("")
            if !window.setFrameUsingName(page.frameName) {
                let top = window.frame.maxY
                window.setContentSize(page.initialSize)
                if wasLoaded {
                    window.setFrameTopLeftPoint(CGPoint(x: window.frame.minX, y: top))
                } else {
                    window.center()
                }
            }
            window.setFrameAutosaveName(page.frameName)
        }
        window.title = page.title
        NSApp.activate()
        window.deminiaturize(nil)
        showWindow(nil)
        window.makeKeyAndOrderFront(nil)
        onRefresh?()
    }

    func windowWillClose(_ notification: Notification) {
        state.guidePlayback.update(visibleAndActive: false, allowsMotion: false)
        window?.saveFrame(usingName: state.page.frameName)
        window?.contentView = nil
        window = nil
        if state.page == .onboarding { onFinishOnboarding?() }
    }

    private func perform(_ action: SettingsAction) {
        switch action {
        case .openSettings: onOpenSettings?()
        case .request(let kind):
            if onRequestPermission?(kind) == true { state.didRequest(kind) }
        case .systemSettings(let kind): onOpenSystemSettings?(kind)
        case .refresh:
            state.beginRefresh()
            onRefresh?()
        case .setAutomaticNavigation(let value): onSetAutomaticNavigation?(value)
        case .setLoginItem(let value): onSetLoginItem?(value)
        case .openLoginItems: onOpenLoginItems?()
        case .tryPanel: onTryPanel?()
        case .revealApp: onRevealApp?()
        case .close: close()
        }
    }
}
