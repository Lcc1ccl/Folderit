import AppKit
import FolderitDomain
import FolderitServices
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let presentation: MenuBarStatusItemPresentation
    private var item: NSStatusItem?
    private var language = FolderitLanguage.current
    private var status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let automaticNavigationItem = NSMenuItem(title: "自动定位到 Finder", action: nil, keyEquivalent: "")
    private let pinnedSectionHeader = NSMenuItem.sectionHeader(title: "已钉住")
    private let pinnedLeadingSeparator = NSMenuItem.separator()
    private let actionsSeparator = NSMenuItem.separator()
    private var pinnedMenuItems: [NSMenuItem] = []
    private var displayedPinnedPaths: [String] = []
    private weak var statusMenu: NSMenu?
    var onOpenSettings: (() -> Void)?
    var onOpenGuide: (() -> Void)?
    var onToggleAutomaticNavigation: (() -> Void)?
    var onOpenPinnedDirectory: ((URL) -> Void)?

    init(statusItemPresentation: MenuBarStatusItemPresentation = .default) {
        presentation = statusItemPresentation
    }

    func installMenu(showsIcon: Bool) {
        let length = presentation.itemLength == .square ? NSStatusItem.squareLength : NSStatusItem.variableLength
        let item = NSStatusBar.system.statusItem(withLength: length)
        if let button = item.button {
            if case .symbol(let name) = presentation.content,
                let image = NSImage(systemSymbolName: name, accessibilityDescription: presentation.accessibilityLabel)
            {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = presentation.accessibilityLabel
            }
            button.toolTip = presentation.toolTip
            button.setAccessibilityLabel(presentation.accessibilityLabel)
        }
        self.item = item
        rebuildMenus()
        setIconVisible(showsIcon)
    }

    func updateLanguage(_ language: FolderitLanguage) {
        self.language = language
        rebuildMenus()
    }

    private func rebuildMenus() {
        guard let item else { return }
        item.menu?.removeAllItems()
        pinnedMenuItems.removeAll()
        displayedPinnedPaths.removeAll()
        automaticNavigationItem.title = language.text("settings.autoNavigate")
        pinnedSectionHeader.title = language.text("search.section.pinned")
        let settings = language.text("menu.settings")
        let quit = language.text("menu.quit")
        let editTitle = language.text("menu.edit")
        let menu = NSMenu(title: "Folderit")
        menu.addItem(.sectionHeader(title: "Folderit"))
        status = NSMenuItem(title: language.text("menu.checking"), action: nil, keyEquivalent: "")
        menu.addItem(status)
        automaticNavigationItem.target = self
        automaticNavigationItem.action = #selector(toggleAutomaticNavigation)
        automaticNavigationItem.image = NSImage(systemSymbolName: "location", accessibilityDescription: nil)
        menu.addItem(automaticNavigationItem)
        pinnedLeadingSeparator.isHidden = true
        pinnedSectionHeader.isHidden = true
        menu.addItem(pinnedLeadingSeparator)
        menu.addItem(pinnedSectionHeader)
        menu.addItem(actionsSeparator)
        add(settings, symbol: "gearshape", action: #selector(showSettings), key: ",", to: menu)
        add(language.text("menu.guide"), symbol: "book", action: #selector(showGuide), to: menu)
        menu.addItem(.separator())
        add(
            quit, symbol: "rectangle.portrait.and.arrow.right", action: #selector(NSApplication.terminate(_:)),
            key: "q", target: NSApp, to: menu
        )
        statusMenu = menu
        item.menu = menu

        // A status menu is not the responder chain menu for a key settings window.
        let main = NSMenu()
        let appItem = main.addItem(withTitle: "Folderit", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "Folderit")
        add(settings, symbol: "gearshape", action: #selector(showSettings), key: ",", to: appMenu)
        add(language.text("menu.guide"), symbol: "book", action: #selector(showGuide), to: appMenu)
        appMenu.addItem(withTitle: language.text("menu.closeWindow"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let edit = NSMenu(title: editTitle)
        for (titleKey, selector, key) in [
            ("menu.undo", "undo:", "z"), ("menu.cut", "cut:", "x"), ("menu.copy", "copy:", "c"),
            ("menu.paste", "paste:", "v"), ("menu.selectAll", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: language.text(titleKey), action: Selector(selector), keyEquivalent: key)
        }
        main.addItem(withTitle: editTitle, action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main
    }

    func setIconVisible(_ visible: Bool) { item?.isVisible = visible }

    func update(permission: PermissionState?, automaticNavigation: Bool, pinnedDirectories: [URL] = []) {
        automaticNavigationItem.state = automaticNavigation ? .on : .off
        updatePinnedMenuItems(pinnedDirectories)

        let (title, symbol) =
            switch (permission, automaticNavigation) {
            case (.allGranted, true): (language.text("menu.followingFinder"), "circle.fill")
            case (.allGranted, false), (.automationMissing, false): (language.text("menu.searchOnly"), "magnifyingglass")
            case (.automationMissing, true): (language.text("menu.searchWithoutFinder"), "magnifyingglass")
            case (.bothMissing, _), (.accessibilityMissing, _): (language.text("menu.accessibilityRequired"), "exclamationmark.circle")
            case (nil, _): (language.text("menu.checking"), "clock")
            }
        guard status.title != title else { return }
        status.title = title
        let followsFinder = permission == .allGranted && automaticNavigation
        let view = NSHostingView(rootView: MenuBarStatus(title: title, symbol: symbol, followsFinder: followsFinder))
        view.frame.size = view.fittingSize
        status.view = view
        item?.button?.toolTip = "Folderit · \(title)"
    }

    private func updatePinnedMenuItems(_ pinnedDirectories: [URL]) {
        guard let statusMenu else { return }
        let limited = Array(pinnedDirectories.prefix(5))
        let paths = limited.map { $0.standardizedFileURL.path }
        guard paths != displayedPinnedPaths else { return }
        displayedPinnedPaths = paths

        for oldItem in pinnedMenuItems {
            statusMenu.removeItem(oldItem)
        }
        pinnedMenuItems.removeAll()

        let hasPins = !limited.isEmpty
        pinnedLeadingSeparator.isHidden = !hasPins
        pinnedSectionHeader.isHidden = !hasPins

        let insertBaseIndex = statusMenu.index(of: actionsSeparator)
        guard insertBaseIndex >= 0 else { return }

        for (offset, url) in limited.enumerated() {
            let name = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
            let menuItem = NSMenuItem(title: name, action: #selector(openPinnedDirectory(_:)), keyEquivalent: "")
            menuItem.target = self
            menuItem.representedObject = url
            menuItem.toolTip = url.path
            let folderImage = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)
            folderImage?.isTemplate = true
            menuItem.image = folderImage
            statusMenu.insertItem(menuItem, at: insertBaseIndex + offset)
            pinnedMenuItems.append(menuItem)
        }
    }

    private func add(
        _ title: String, symbol: String, action: Selector, key: String = "", target: AnyObject? = nil,
        to menu: NSMenu
    ) {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        entry.target = target ?? self
        entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    @objc private func showSettings() { onOpenSettings?() }
    @objc private func showGuide() { onOpenGuide?() }
    @objc private func toggleAutomaticNavigation() { onToggleAutomaticNavigation?() }

    @objc private func openPinnedDirectory(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        onOpenPinnedDirectory?(url)
    }
}

private struct MenuBarStatus: View {
    let title: String
    let symbol: String
    let followsFinder: Bool

    var body: some View {
        Group {
            if followsFinder {
                StatusBadge(title: title, symbol: symbol)
            } else {
                Label(title, systemImage: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 26)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

struct StatusBadge: View {
    let title: String
    let symbol: String
    var isEnabled = true

    private var color: Color { Color(nsColor: isEnabled ? FolderitPalette.enabledLabel : FolderitPalette.disabledLabel) }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: symbol == "circle.fill" ? 7 : 11, weight: .semibold))
                .accessibilityHidden(true)
            Text(title).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.14), in: Capsule())
        .fixedSize()
    }
}
