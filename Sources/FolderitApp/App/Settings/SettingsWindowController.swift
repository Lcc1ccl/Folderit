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
        case .onboarding: CGSize(width: 760, height: 566)
        case .settings: CGSize(width: 604, height: 648)
        }
    }

    var frameName: String {
        self == .onboarding ? "FolderitGuideWindow" : "FolderitSettingsWindow"
    }
}

enum SoftwareUpdateState: Equatable {
    case unavailable
    case idle
    case checking
    case current
    case available(version: String, build: Int)
    case downloading
    case installing
    case failed(String)

    var isInProgress: Bool {
        switch self {
        case .checking, .downloading, .installing: true
        default: false
        }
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

    enum CapabilityStatus: Equatable {
        case checking
        case needsAccessibility
        case available(NavigationStatus)
    }

    enum NavigationStatus: Equatable {
        case enabled
        case switchedOff
        case finderUnavailable
    }

    var page: SettingsPage = .onboarding
    private(set) var permissions: PermissionSnapshot?
    var permission: PermissionState? { permissions?.state }
    private(set) var automaticNavigation = true
    var showsMenuBarIcon = true
    var appearance: FolderitAppearance = .system
    private(set) var searchOverlayPosition: SearchOverlayPosition = .vertical
    var loginItemEnabled = false
    var loginItemRequiresApproval = false
    var loginItemMessage: String?
    var automaticallyCheckForUpdates = true
    var softwareUpdate: SoftwareUpdateState = .unavailable
    private(set) var refreshStatus: RefreshStatus = .idle
    private(set) var usesAccessibilitySettings = false
    var isRequestingFinder = false
    var showsHelp = false
    let guidePlayback = GuidePlayback()

    var capabilityStatus: CapabilityStatus {
        guard let permission else { return .checking }
        guard permission.accessibilityGranted else { return .needsAccessibility }
        guard automaticNavigation else { return .available(.switchedOff) }
        return .available(permission.automationGranted ? .enabled : .finderUnavailable)
    }

    var trialMode: SetupMasthead.Mode {
        switch capabilityStatus {
        case .checking, .needsAccessibility: .setup
        case .available(.enabled): .navigation
        case .available: .search
        }
    }

    func updatePermissions(_ permissions: PermissionSnapshot) {
        if self.permissions != permissions {
            self.permissions = permissions
            if permissions.accessibilityGranted { usesAccessibilitySettings = true }
            if permissions.state == .allGranted { showsHelp = false }
        }
        if refreshStatus == .refreshing { refreshStatus = .checked }
    }

    func updatePreferences(automaticNavigation: Bool, showsMenuBarIcon: Bool, appearance: FolderitAppearance,
                           searchOverlayPosition: SearchOverlayPosition) {
        self.automaticNavigation = automaticNavigation
        self.showsMenuBarIcon = showsMenuBarIcon
        self.appearance = appearance
        self.searchOverlayPosition = searchOverlayPosition
    }

    func beginRefresh() { refreshStatus = .refreshing }
    func clearRefreshFeedback() {
        if refreshStatus == .checked { refreshStatus = .idle }
    }
    func followAccessibilityInstructions() {
        usesAccessibilitySettings = true
        showsHelp = true
    }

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
    case setSearchOverlayPosition(SearchOverlayPosition)
    case setMenuBarIcon(Bool)
    case setAppearance(FolderitAppearance)
    case setLoginItem(Bool)
    case setAutomaticUpdateChecks(Bool)
    case checkForUpdates
    case installUpdate
    case openFinder
    case openLoginItems
    case openGuide
    case tryPanel
    case revealApp
    case close
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    var onOpenSettings: (() -> Void)?
    var onRequestPermission: ((PermissionKind) -> Void)?
    var onOpenSystemSettings: ((PermissionKind) -> Void)?
    var onRefresh: (() -> Void)?
    var onWindowVisibilityChanged: (() -> Void)?
    var onSetAutomaticNavigation: ((Bool) -> Void)?
    var onSetSearchOverlayPosition: ((SearchOverlayPosition) -> Void)?
    var onSetMenuBarIcon: ((Bool) -> Void)?
    var onSetAppearance: ((FolderitAppearance) -> Void)?
    var onSetLoginItem: ((Bool) -> Void)?
    var onUpdateCheckPreferenceChanged: ((Bool) -> Void)?
    var onCheckForUpdates: (() -> Void)?
    var onInstallUpdate: (() -> Void)?
    var onOpenFinder: (() -> Void)?
    var onOpenLoginItems: (() -> Void)?
    var onFinishOnboarding: (() -> Void)?
    var onTryPanel: (() -> Void)?
    var onRevealApp: (() -> Void)?

    private let state = SettingsWindowState()
    private var promotedActivationPolicy = false

    var isShowingWindow: Bool {
        guard let window else { return false }
        return window.isVisible && !window.isMiniaturized && !NSApp.isHidden
    }

    init() {
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    func showOnboarding() { present(.onboarding) }
    func showSettings() { present(.settings) }
    func bringBackWindow() -> Bool {
        guard window != nil else { return false }
        present(state.page)
        return true
    }

    func updatePermissions(_ permissions: PermissionSnapshot) {
        state.updatePermissions(permissions)
    }

    func updatePreferences(automaticNavigation: Bool, showsMenuBarIcon: Bool, appearance: FolderitAppearance,
                           searchOverlayPosition: SearchOverlayPosition) {
        state.updatePreferences(
            automaticNavigation: automaticNavigation, showsMenuBarIcon: showsMenuBarIcon, appearance: appearance,
            searchOverlayPosition: searchOverlayPosition
        )
    }

    func updateFinderRequest(inProgress: Bool) {
        state.isRequestingFinder = inProgress
    }

    func updateLoginItem(enabled: Bool, requiresApproval: Bool, message: String?) {
        state.loginItemEnabled = enabled
        state.loginItemRequiresApproval = requiresApproval
        state.loginItemMessage = message
    }

    func updateSoftwareUpdate(_ update: SoftwareUpdateState) {
        state.softwareUpdate = update
    }

    func updateAutomaticUpdateChecks(enabled: Bool) {
        state.automaticallyCheckForUpdates = enabled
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
            panel.collectionBehavior.insert(.moveToActiveSpace)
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
        if NSApp.activationPolicy() == .accessory {
            promotedActivationPolicy = NSApp.setActivationPolicy(.regular)
        }
        if NSApp.isHidden { NSApp.unhide(nil) }
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // An accessory app can still be waiting for the WindowServer to switch
        // activation policies. Order this explicitly opened window now.
        window.orderFrontRegardless()
        onWindowVisibilityChanged?()
    }

    func windowWillClose(_ notification: Notification) {
        state.guidePlayback.update(visibleAndActive: false, allowsMotion: false)
        window?.saveFrame(usingName: state.page.frameName)
        window?.contentView = nil
        window = nil
        if promotedActivationPolicy {
            NSApp.setActivationPolicy(.accessory)
            promotedActivationPolicy = false
        }
        if state.page == .onboarding { onFinishOnboarding?() }
        onWindowVisibilityChanged?()
    }

    func windowDidMiniaturize(_ notification: Notification) { onWindowVisibilityChanged?() }
    func windowDidDeminiaturize(_ notification: Notification) { onWindowVisibilityChanged?() }

    private func perform(_ action: SettingsAction) {
        switch action {
        case .openSettings: onOpenSettings?()
        case .request(let kind):
            if kind == .accessibility { state.followAccessibilityInstructions() }
            onRequestPermission?(kind)
        case .systemSettings(let kind):
            if kind == .accessibility { state.followAccessibilityInstructions() }
            onOpenSystemSettings?(kind)
        case .refresh:
            state.beginRefresh()
            onRefresh?()
        case .setAutomaticNavigation(let value): onSetAutomaticNavigation?(value)
        case .setSearchOverlayPosition(let position): onSetSearchOverlayPosition?(position)
        case .setMenuBarIcon(let value): onSetMenuBarIcon?(value)
        case .setAppearance(let value): onSetAppearance?(value)
        case .setLoginItem(let value): onSetLoginItem?(value)
        case .setAutomaticUpdateChecks(let value): onUpdateCheckPreferenceChanged?(value)
        case .checkForUpdates: onCheckForUpdates?()
        case .installUpdate: onInstallUpdate?()
        case .openFinder: onOpenFinder?()
        case .openLoginItems: onOpenLoginItems?()
        case .openGuide: showOnboarding()
        case .tryPanel: onTryPanel?()
        case .revealApp: onRevealApp?()
        case .close: close()
        }
    }
}
