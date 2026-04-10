import AppKit
import FolderSwingDomain

@MainActor
final class MenuBarController {
    private var statusItem: NSStatusItem?
    private weak var permissionMenuItem: NSMenuItem?
    private weak var dialogMenuItem: NSMenuItem?
    private weak var recommendationMenuItem: NSMenuItem?
    private(set) var recommendedItemCount = 0

    func installMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "FolderSwing"

        let menu = NSMenu()

        let permissionItem = NSMenuItem(title: "Permissions: checking…", action: nil, keyEquivalent: "")
        permissionItem.isEnabled = false
        menu.addItem(permissionItem)
        self.permissionMenuItem = permissionItem

        let dialogItem = NSMenuItem(title: "Dialog flow: idle", action: nil, keyEquivalent: "")
        dialogItem.isEnabled = false
        menu.addItem(dialogItem)
        self.dialogMenuItem = dialogItem

        let recommendationItem = NSMenuItem(title: "Recommended items: 0", action: nil, keyEquivalent: "")
        recommendationItem.isEnabled = false
        menu.addItem(recommendationItem)
        self.recommendationMenuItem = recommendationItem

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit FolderSwing", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        item.menu = menu
        statusItem = item
    }

    func updatePermissionState(_ state: PermissionState) {
        permissionMenuItem?.title = "Permissions: \(state.rawValue)"
    }

    func updateDialogState(_ state: String) {
        dialogMenuItem?.title = "Dialog flow: \(state)"
    }

    func updateRecommendedItemCount(_ count: Int) {
        recommendedItemCount = count
        recommendationMenuItem?.title = "Recommended items: \(count)"
    }
}
