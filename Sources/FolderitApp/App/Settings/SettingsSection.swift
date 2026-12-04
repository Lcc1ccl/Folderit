import AppKit
import FolderitDomain

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case navigation
    case appearance
    case permissions
    case about

    var id: Self { self }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .navigation: "magnifyingglass"
        case .appearance: "paintpalette"
        case .permissions: "lock.shield"
        case .about: "info.circle"
        }
    }

    var toolbarIdentifier: NSToolbarItem.Identifier {
        NSToolbarItem.Identifier("Folderit.Settings.\(rawValue)")
    }

    var accessibilityIdentifier: String {
        "settings.tab.\(rawValue)"
    }

    static func from(toolbarIdentifier: NSToolbarItem.Identifier) -> Self? {
        allCases.first { $0.toolbarIdentifier == toolbarIdentifier }
    }

    func title(in language: FolderitLanguage) -> String {
        switch self {
        case .general: language.text("settings.general")
        case .navigation: language.text("settings.tab.navigation")
        case .appearance: language.text("settings.appearance")
        case .permissions: language.text("settings.tab.permissions")
        case .about: language.text("settings.tab.about")
        }
    }
}
