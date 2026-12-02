import AppKit
import FolderitDomain
import FolderitServices
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private let presentation: MenuBarStatusItemPresentation
    private var item: NSStatusItem?
    private let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    var onOpenSettings: (() -> Void)?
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
        let menu = NSMenu(title: "Folderit")
        menu.addItem(.sectionHeader(title: "Folderit"))
        menu.addItem(status)
        menu.addItem(.separator())
        add("设置…", symbol: "gearshape", action: #selector(showSettings), key: ",", to: menu)
        menu.addItem(.separator())
        add(
            "退出", symbol: "rectangle.portrait.and.arrow.right", action: #selector(NSApplication.terminate(_:)),
            key: "q", target: NSApp, to: menu
        )
        item.menu = menu
        self.item = item
        setIconVisible(showsIcon)

        // A status menu is not the responder chain menu for a key settings window.
        let main = NSMenu()
        let appItem = main.addItem(withTitle: "Folderit", action: nil, keyEquivalent: "")
        let appMenu = NSMenu(title: "Folderit")
        add("设置…", symbol: "gearshape", action: #selector(showSettings), key: ",", to: appMenu)
        add("使用指南…", symbol: "book", action: #selector(showGuide), to: appMenu)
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

    func setIconVisible(_ visible: Bool) { item?.isVisible = visible }

    func update(permission: PermissionState?, automaticNavigation: Bool) {
        let (title, symbol) =
            switch (permission, automaticNavigation) {
            case (.allGranted, true): ("正在跟随 Finder", "circle.fill")
            case (.allGranted, false), (.automationMissing, false): ("仅使用搜索", "magnifyingglass")
            case (.automationMissing, true): ("搜索可用 · Finder 未连接", "magnifyingglass")
            case (.bothMissing, _), (.accessibilityMissing, _): ("需要辅助功能权限", "exclamationmark.circle")
            case (nil, _): ("正在检查权限…", "clock")
            }
        guard status.title != title else { return }
        status.title = title
        let followsFinder = permission == .allGranted && automaticNavigation
        let view = NSHostingView(rootView: MenuBarStatus(title: title, symbol: symbol, followsFinder: followsFinder))
        view.frame.size = view.fittingSize
        status.view = view
        item?.button?.toolTip = "Folderit · \(title)"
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
