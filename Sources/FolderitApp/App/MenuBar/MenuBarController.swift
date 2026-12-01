import AppKit
import FolderitDomain
import FolderitServices

@MainActor
final class MenuBarController: NSObject {
    private let presentation: MenuBarStatusItemPresentation
    private var item: NSStatusItem?
    private let status = NSMenuItem(title: "正在检查权限…", action: nil, keyEquivalent: "")
    var onOpenSettings: (() -> Void)?
    var onOpenGuide: (() -> Void)?

    init(statusItemPresentation: MenuBarStatusItemPresentation = .default) {
        presentation = statusItemPresentation
    }

    func installMenu() {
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
        let menu = NSMenu(title: "Folderit")
        menu.addItem(.sectionHeader(title: "Folderit"))
        menu.addItem(status)
        menu.addItem(.separator())
        add("设置…", symbol: "gearshape", action: #selector(showSettings), key: ",", to: menu)
        add("使用指南…", symbol: "book", action: #selector(showGuide), to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出 Folderit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        self.item = item

        // A status menu is not the responder chain menu for a key settings window.
        let main = NSMenu()
        let appItem = main.addItem(withTitle: "Folderit", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "Folderit")
        add("设置…", symbol: "gearshape", action: #selector(showSettings), key: ",", to: appMenu)
        appMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Folderit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        let edit = NSMenu(title: "编辑")
        for (title, selector, key) in [
            ("撤销", "undo:", "z"), ("剪切", "cut:", "x"), ("复制", "copy:", "c"),
            ("粘贴", "paste:", "v"), ("全选", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
        }
        main.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main
    }

    func update(permission: PermissionState, automaticNavigation: Bool) {
        let title: String =
            switch permission {
            case .allGranted: automaticNavigation ? "正在跟随 Finder" : "仅使用搜索"
            case .automationMissing: "搜索可用 · Finder 未授权"
            case .bothMissing, .accessibilityMissing: "需要辅助功能权限"
            }
        status.title = title
        let symbol = permission.accessibilityGranted ? "checkmark.circle" : "exclamationmark.circle"
        status.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        item?.button?.toolTip = "Folderit · \(title)"
    }

    private func add(_ title: String, symbol: String, action: Selector, key: String = "", to menu: NSMenu) {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        entry.target = self
        entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
    }

    @objc private func showSettings() { onOpenSettings?() }
    @objc private func showGuide() { onOpenGuide?() }
}
