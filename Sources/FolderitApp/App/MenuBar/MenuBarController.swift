import AppKit
import FolderitDomain
import FolderitServices
import SwiftUI

enum MenuBarStatus: String, CaseIterable {
    case searchOnly
    case followingFinder
    case waitingForPermissions

    init(permission: PermissionState?, automaticNavigation: Bool) {
        switch (permission, automaticNavigation) {
        case (.allGranted, true): self = .followingFinder
        case (.allGranted, false), (.automationMissing, _): self = .searchOnly
        case (.accessibilityMissing, _), (.bothMissing, _), (nil, _): self = .waitingForPermissions
        }
    }

    func title(in language: FolderitLanguage) -> String { language.text("menu.\(rawValue)") }

    var color: NSColor {
        switch self {
        case .searchOnly: .systemYellow
        case .followingFinder: .systemGreen
        case .waitingForPermissions: .systemRed
        }
    }
}

@MainActor
final class MenuBarController: NSObject {
    private let presentation: MenuBarStatusItemPresentation
    private var item: NSStatusItem?
    private var language = FolderitLanguage.current
    private var status: MenuBarStatus = .waitingForPermissions
    private let statusRow = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    var onOpenSettings: (() -> Void)?
    var onOpenPermissions: (() -> Void)?
    var onOpenGuide: (() -> Void)?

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
        let settings = language.text("menu.settings")
        let quit = language.text("menu.quit")
        let editTitle = language.text("menu.edit")
        let menu = NSMenu(title: "Folderit")
        statusRow.target = self
        statusRow.action = #selector(showPermissions)
        renderStatus()
        menu.addItem(statusRow)
        menu.addItem(.separator())
        add(settings, symbol: "gearshape", action: #selector(showSettings), key: ",", to: menu)
        add(language.text("menu.guide"), symbol: "book", action: #selector(showGuide), to: menu)
        menu.addItem(.separator())
        add(
            quit, symbol: "rectangle.portrait.and.arrow.right", action: #selector(NSApplication.terminate(_:)),
            key: "q", target: NSApp, to: menu
        )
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

    func update(permission: PermissionState?, automaticNavigation: Bool) {
        let next = MenuBarStatus(permission: permission, automaticNavigation: automaticNavigation)
        guard status != next else { return }
        status = next
        renderStatus()
    }

    private func renderStatus() {
        let configuration = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
            .applying(.init(paletteColors: [status.color]))
        let dot = NSImage(systemSymbolName: "circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        dot?.isTemplate = false
        statusRow.title = status.title(in: language)
        statusRow.image = dot
        item?.button?.toolTip = "Folderit · \(statusRow.title)"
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
    @objc private func showPermissions() { onOpenPermissions?() }
    @objc private func showGuide() { onOpenGuide?() }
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
