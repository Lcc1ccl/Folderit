import AppKit
import FolderitDomain
import FolderitServices
import Observation
import SwiftUI

enum SettingsPage {
    case onboarding
    case settings

    func title(in language: FolderitLanguage) -> String {
        switch self {
        case .onboarding: language.text("window.guide")
        case .settings: language.text("window.settings")
        }
    }

    var initialSize: CGSize {
        switch self {
        case .onboarding: CGSize(width: 1120, height: 630)
        case .settings: SettingsMetrics.defaultSettingsSize
        }
    }

    var minimumSize: CGSize {
        switch self {
        case .onboarding: .zero  // The fixed guide window is sized to fit the display.
        case .settings: CGSize(width: SettingsMetrics.paneWidth, height: SettingsMetrics.minSettingsHeight)
        }
    }

    var frameName: String {
        self == .onboarding ? "FolderitGuideWindow" : "FolderitSettingsWindow.Toolbar.v1"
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
    var selectedSection: SettingsSection = .general
    private(set) var permissions: PermissionSnapshot?
    var permission: PermissionState? { permissions?.state }
    private(set) var automaticNavigation = true
    var showsAutoNavigationEcho = true
    var doubleTapOptionEnabled = true
    var finderTypeSearchEnabled = true
    var finderTypeSearchProblem: String?
    var showsMenuBarIcon = true
    var appearance: FolderitAppearance = .system
    private(set) var searchOverlayPosition: SearchOverlayPosition = .vertical
    var glassTransparency: Double = 0.65
    var horizontalPlacement: OverlayHorizontalPlacement = .leading
    var languageSelection = FolderitLanguage.system
    var language = FolderitLanguage.current
    var loginItemEnabled = false
    var loginItemRequiresApproval = false
    var loginItemMessage: String?
    var automaticallyCheckForUpdates = true
    var softwareUpdate: SoftwareUpdateState = .unavailable
    var loginItemErrorDetail: String?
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

    func updatePreferences(
        automaticNavigation: Bool,
        showsMenuBarIcon: Bool,
        appearance: FolderitAppearance,
        searchOverlayPosition: SearchOverlayPosition = .vertical,
        showsAutoNavigationEcho: Bool = true,
        doubleTapOptionEnabled: Bool = true,
        glassTransparency: Double = 0.65,
        horizontalPlacement: OverlayHorizontalPlacement = .leading
    ) {
        self.automaticNavigation = automaticNavigation
        self.showsMenuBarIcon = showsMenuBarIcon
        self.appearance = appearance
        self.searchOverlayPosition = searchOverlayPosition
        self.showsAutoNavigationEcho = showsAutoNavigationEcho
        self.doubleTapOptionEnabled = doubleTapOptionEnabled
        self.glassTransparency = glassTransparency
        self.horizontalPlacement = horizontalPlacement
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

    func selectSection(_ section: SettingsSection) {
        guard selectedSection != section else { return }
        selectedSection = section
    }
}

enum SettingsAction {
    case openSettings
    case selectSection(SettingsSection)
    case request(PermissionKind)
    case systemSettings(PermissionKind)
    case refresh
    case setAutomaticNavigation(Bool)
    case setSearchOverlayPosition(SearchOverlayPosition)
    case setAutoNavigationEcho(Bool)
    case setDoubleTapOption(Bool)
    case setFinderTypeSearch(Bool)
    case setMenuBarIcon(Bool)
    case setAppearance(FolderitAppearance)
    case setGlassTransparency(Double)
    case setHorizontalPlacement(OverlayHorizontalPlacement)
    case setLanguage(FolderitLanguage)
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
final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    var onOpenSettings: (() -> Void)?
    var onRequestPermission: ((PermissionKind) -> Void)?
    var onOpenSystemSettings: ((PermissionKind) -> Void)?
    var onRefresh: (() -> Void)?
    var onWindowVisibilityChanged: (() -> Void)?
    var onSetAutomaticNavigation: ((Bool) -> Void)?
    var onSetSearchOverlayPosition: ((SearchOverlayPosition) -> Void)?
    var onSetAutoNavigationEcho: ((Bool) -> Void)?
    var onSetDoubleTapOption: ((Bool) -> Void)?
    var onSetFinderTypeSearch: ((Bool) -> Void)?
    var onSetMenuBarIcon: ((Bool) -> Void)?
    var onSetAppearance: ((FolderitAppearance) -> Void)?
    var onSetGlassTransparency: ((Double) -> Void)?
    var onSetHorizontalPlacement: ((OverlayHorizontalPlacement) -> Void)?
    var onSetLanguage: ((FolderitLanguage) -> Void)?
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
    private var temporaryPresentationObserver: NSObjectProtocol?
    private var settingsToolbar: NSToolbar?
    private var hasSizedSettingsWindow = false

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
    func showSettings(section: SettingsSection) {
        state.selectSection(section)
        present(.settings)
    }

    func bringBackWindow() -> Bool {
        guard window != nil else { return false }
        present(state.page)
        return true
    }

    func updatePermissions(_ permissions: PermissionSnapshot) {
        state.updatePermissions(permissions)
    }

    func updatePreferences(
        automaticNavigation: Bool,
        showsMenuBarIcon: Bool,
        appearance: FolderitAppearance,
        searchOverlayPosition: SearchOverlayPosition = .vertical,
        showsAutoNavigationEcho: Bool = true,
        doubleTapOptionEnabled: Bool = true,
        glassTransparency: Double = 0.65,
        horizontalPlacement: OverlayHorizontalPlacement = .leading
    ) {
        state.updatePreferences(
            automaticNavigation: automaticNavigation,
            showsMenuBarIcon: showsMenuBarIcon,
            appearance: appearance,
            searchOverlayPosition: searchOverlayPosition,
            showsAutoNavigationEcho: showsAutoNavigationEcho,
            doubleTapOptionEnabled: doubleTapOptionEnabled,
            glassTransparency: glassTransparency,
            horizontalPlacement: horizontalPlacement
        )
    }

    func updateFinderTypeSearch(enabled: Bool, problem: String?) {
        state.finderTypeSearchEnabled = enabled
        state.finderTypeSearchProblem = problem
    }

    func updateFinderRequest(inProgress: Bool) {
        state.isRequestingFinder = inProgress
    }

    func updateLanguage(selection: FolderitLanguage, resolved language: FolderitLanguage) {
        if state.languageSelection != selection { state.languageSelection = selection }
        guard state.language != language else { return }
        state.language = language
        refreshToolbarLabels()
        updateWindowTitle()
    }

    func updateLoginItem(enabled: Bool, requiresApproval: Bool, errorDetail: String?) {
        state.loginItemEnabled = enabled
        state.loginItemRequiresApproval = requiresApproval
        state.loginItemErrorDetail = errorDetail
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
                styleMask: Self.styleMask(for: page),
                backing: .buffered, defer: false
            )
            panel.isReleasedWhenClosed = false
            panel.collectionBehavior.insert(.moveToActiveSpace)
            panel.delegate = self
            let content = NSHostingView(
                rootView: SettingsContent(
                    state: state,
                    act: { [weak self] in self?.perform($0) },
                    onPreferredContentHeight: { [weak self] height in
                        self?.updateSettingsContentHeight(height)
                    }
                )
            )
            content.sizingOptions = []
            panel.contentView = content
            self.window = panel
        }
        guard let window else { return }
        applyWindowChrome(for: page, to: window)
        if !wasLoaded || previousPage != page {
            if wasLoaded { window.saveFrame(usingName: previousPage.frameName) }
            window.setFrameAutosaveName("")
            hasSizedSettingsWindow = false
            let restoredFrame = window.setFrameUsingName(page.frameName)
            if page == .onboarding, let screen = window.screen ?? NSScreen.main {
                let anchor = wasLoaded || restoredFrame ? window.frame : nil
                window.setFrame(Self.onboardingFrame(in: screen.visibleFrame, near: anchor), display: true)
            } else if page == .onboarding || !restoredFrame {
                let topLeft = CGPoint(x: window.frame.minX, y: window.frame.maxY)
                window.setContentSize(page.initialSize)
                if wasLoaded || restoredFrame {
                    window.setFrameTopLeftPoint(topLeft)
                } else {
                    window.center()
                }
            } else {
                Self.fitSettingsContentSize(
                    width: SettingsMetrics.paneWidth,
                    height: window.contentRect(forFrameRect: window.frame).height,
                    on: window,
                    animated: false
                )
            }
            window.setFrameAutosaveName(page.frameName)
        }
        updateWindowTitle()
        if NSApp.activationPolicy() == .accessory {
            promotedActivationPolicy = NSApp.setActivationPolicy(.regular)
        }
        if NSApp.isHidden { NSApp.unhide(nil) }
        window.deminiaturize(nil)
        if NSApp.isActive {
            endTemporaryPresentation()
            window.makeKeyAndOrderFront(nil)
        } else {
            presentBeforeActivation(window)
        }
        onWindowVisibilityChanged?()
    }

    private func presentBeforeActivation(_ window: NSWindow) {
        if temporaryPresentationObserver == nil {
            let previousPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
            temporaryPresentationObserver = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] notification in
                guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.processIdentifier != previousPID, app.processIdentifier != getpid() else { return }
                MainActor.assumeIsolated { self?.endTemporaryPresentation() }
            }
        }
        // Keep explicitly opened settings visible while AppKit decides whether to activate us.
        window.level = .floating
        window.orderFrontRegardless()
        NSApp.activate()
    }

    func finishPendingPresentation() {
        guard temporaryPresentationObserver != nil else { return }
        endTemporaryPresentation()
        if isShowingWindow { window?.makeKeyAndOrderFront(nil) }
    }

    private func endTemporaryPresentation() {
        guard let observer = temporaryPresentationObserver else { return }
        temporaryPresentationObserver = nil
        NSWorkspace.shared.notificationCenter.removeObserver(observer)
        window?.level = .normal
    }

    func windowWillClose(_ notification: Notification) {
        endTemporaryPresentation()
        state.guidePlayback.update(visibleAndActive: false, allowsMotion: false)
        window?.saveFrame(usingName: state.page.frameName)
        window?.toolbar = nil
        window?.contentView = nil
        window = nil
        settingsToolbar = nil
        hasSizedSettingsWindow = false
        if promotedActivationPolicy {
            NSApp.setActivationPolicy(.accessory)
            promotedActivationPolicy = false
        }
        if state.page == .onboarding { onFinishOnboarding?() }
        onWindowVisibilityChanged?()
    }

    func windowDidBecomeKey(_ notification: Notification) { endTemporaryPresentation() }

    func windowDidMiniaturize(_ notification: Notification) {
        endTemporaryPresentation()
        onWindowVisibilityChanged?()
    }

    func windowDidDeminiaturize(_ notification: Notification) { onWindowVisibilityChanged?() }

    // MARK: - Window Chrome & Toolbar

    static func styleMask(for page: SettingsPage) -> NSWindow.StyleMask {
        switch page {
        case .settings: [.titled, .closable, .miniaturizable]
        case .onboarding: [.titled, .closable, .miniaturizable, .fullSizeContentView]
        }
    }

    private func applyWindowChrome(for page: SettingsPage, to window: NSWindow) {
        window.styleMask = Self.styleMask(for: page)
        window.contentMinSize = page.minimumSize
        window.titleVisibility = page == .onboarding ? .hidden : .visible
        window.titlebarAppearsTransparent = page == .onboarding
        window.isMovableByWindowBackground = false
        if page == .settings {
            window.titlebarSeparatorStyle = .automatic
            window.toolbarStyle = .preference
            let toolbar = ensureSettingsToolbar()
            if window.toolbar !== toolbar {
                window.toolbar = toolbar
            }
            toolbar.selectedItemIdentifier = state.selectedSection.toolbarIdentifier
            refreshToolbarLabels()
        } else {
            window.titlebarSeparatorStyle = .none
            window.toolbar = nil
        }
    }

    private func ensureSettingsToolbar() -> NSToolbar {
        if let settingsToolbar { return settingsToolbar }
        let toolbar = NSToolbar(identifier: "FolderitSettingsToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        settingsToolbar = toolbar
        return toolbar
    }

    private func refreshToolbarLabels() {
        guard let items = settingsToolbar?.items else { return }
        for item in items {
            guard let section = SettingsSection.from(toolbarIdentifier: item.itemIdentifier) else { continue }
            let title = section.title(in: state.language)
            item.label = title
            item.paletteLabel = title
            item.toolTip = title
            item.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: title)
        }
    }

    private func updateWindowTitle() {
        guard let window else { return }
        if state.page == .settings {
            window.title = state.selectedSection.title(in: state.language)
        } else {
            window.title = state.page.title(in: state.language)
        }
    }

    private func updateSettingsContentHeight(_ contentHeight: CGFloat) {
        guard state.page == .settings, let window, contentHeight > 40 else { return }
        let maxAvailableHeight = max(
            SettingsMetrics.minSettingsHeight,
            min(
                SettingsMetrics.maxSettingsHeight,
                (window.screen?.visibleFrame.height ?? NSScreen.main?.visibleFrame.height ?? 900) - 140
            )
        )
        let targetHeight = min(max(ceil(contentHeight), SettingsMetrics.minSettingsHeight), maxAvailableHeight)
        let animated = hasSizedSettingsWindow && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        hasSizedSettingsWindow = true
        Self.fitSettingsContentSize(
            width: SettingsMetrics.paneWidth,
            height: targetHeight,
            on: window,
            animated: animated
        )
    }

    static func onboardingFrame(in screen: CGRect, near savedFrame: CGRect?) -> CGRect {
        let preferredSize = SettingsPage.onboarding.initialSize
        let width = min(preferredSize.width, screen.width)
        let height = min(preferredSize.height, screen.height)
        let x = (savedFrame?.midX ?? screen.midX) - width / 2
        let top = savedFrame?.maxY ?? (screen.midY + height / 2)
        return CGRect(
            x: min(max(x, screen.minX), screen.maxX - width),
            y: min(max(top - height, screen.minY), screen.maxY - height),
            width: width,
            height: height
        )
    }

    static func fitSettingsContentSize(
        width: CGFloat,
        height: CGFloat,
        on window: NSWindow,
        animated: Bool
    ) {
        let clampedHeight = min(max(height, SettingsMetrics.minSettingsHeight), SettingsMetrics.maxSettingsHeight)
        let currentContent = window.contentRect(forFrameRect: window.frame).size
        guard abs(currentContent.width - width) > 0.5 || abs(currentContent.height - clampedHeight) > 0.5 else {
            return
        }
        let targetFrameSize = window.frameRect(
            forContentRect: NSRect(origin: .zero, size: CGSize(width: width, height: clampedHeight))
        ).size
        let currentFrame = window.frame
        let nextFrame = NSRect(
            x: currentFrame.minX,
            y: currentFrame.maxY - targetFrameSize.height,
            width: targetFrameSize.width,
            height: targetFrameSize.height
        )
        window.setFrame(nextFrame, display: true, animate: animated)
    }

    private func selectSection(_ section: SettingsSection) {
        state.selectSection(section)
        settingsToolbar?.selectedItemIdentifier = section.toolbarIdentifier
        updateWindowTitle()
    }

    @objc private func selectToolbarItem(_ sender: NSToolbarItem) {
        guard let section = SettingsSection.from(toolbarIdentifier: sender.itemIdentifier) else { return }
        selectSection(section)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsSection.allCases.map(\.toolbarIdentifier)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsSection.allCases.map(\.toolbarIdentifier)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsSection.allCases.map(\.toolbarIdentifier)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let section = SettingsSection.from(toolbarIdentifier: itemIdentifier) else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        let title = section.title(in: state.language)
        item.label = title
        item.paletteLabel = title
        item.toolTip = title
        item.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: title)
        item.target = self
        item.action = #selector(selectToolbarItem(_:))
        return item
    }

    // MARK: - Actions

    private func perform(_ action: SettingsAction) {
        switch action {
        case .openSettings: onOpenSettings?()
        case .selectSection(let section): selectSection(section)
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
        case .setAutoNavigationEcho(let value): onSetAutoNavigationEcho?(value)
        case .setDoubleTapOption(let value): onSetDoubleTapOption?(value)
        case .setFinderTypeSearch(let value): onSetFinderTypeSearch?(value)
        case .setMenuBarIcon(let value): onSetMenuBarIcon?(value)
        case .setAppearance(let value): onSetAppearance?(value)
        case .setGlassTransparency(let value): onSetGlassTransparency?(value)
        case .setHorizontalPlacement(let value): onSetHorizontalPlacement?(value)
        case .setLanguage(let language): onSetLanguage?(language)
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
