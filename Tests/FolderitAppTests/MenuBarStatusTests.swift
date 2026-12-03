import AppKit
import FolderitDomain
import Testing

@testable import FolderitApp

struct MenuBarStatusTests {
    @Test(arguments: [true, false])
    func onlyShowsCapabilitiesThatAreAvailable(automaticNavigation: Bool) {
        for permission in [nil, PermissionState.accessibilityMissing, .bothMissing] {
            #expect(MenuBarStatus(permission: permission, automaticNavigation: automaticNavigation) == .waitingForPermissions)
        }
        #expect(MenuBarStatus(permission: .automationMissing, automaticNavigation: automaticNavigation) == .searchOnly)
        #expect(MenuBarStatus(permission: .allGranted, automaticNavigation: automaticNavigation) ==
                (automaticNavigation ? .followingFinder : .searchOnly))
    }

    @Test func statusLabelsHaveDistinctColorsAndTranslations() {
        #expect(MenuBarStatus.searchOnly.color == .systemYellow)
        #expect(MenuBarStatus.followingFinder.color == .systemGreen)
        #expect(MenuBarStatus.waitingForPermissions.color == .systemRed)
        #expect(MenuBarStatus.searchOnly.title(in: .simplifiedChinese) == "仅激活搜索窗口")
        #expect(MenuBarStatus.followingFinder.title(in: .simplifiedChinese) == "Finder自动跟随中")
        #expect(MenuBarStatus.waitingForPermissions.title(in: .simplifiedChinese) == "等待授予系统权限")
        for language in FolderitLanguage.supported {
            let titles = MenuBarStatus.allCases.map { $0.title(in: language) }
            #expect(Set(titles).count == 3)
            #expect(titles.allSatisfy { !$0.isEmpty && !$0.hasPrefix("menu.") })
        }
    }
}
