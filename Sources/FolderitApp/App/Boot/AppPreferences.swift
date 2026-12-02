import AppKit
import FolderitServices

enum FolderitAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: Self { self }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var appKitAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

/// System permissions and login-item registration are always read from macOS.
struct AppPreferences {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            "automaticallyNavigate": true,
            "showsMenuBarIcon": true,
            "automaticallyCheckForUpdates": true,
        ])
    }

    var automaticallyNavigate: Bool {
        get { defaults.bool(forKey: "automaticallyNavigate") }
        nonmutating set { defaults.set(newValue, forKey: "automaticallyNavigate") }
    }

    var dismissedWelcome: Bool {
        get { defaults.bool(forKey: "dismissedWelcome") }
        nonmutating set { defaults.set(newValue, forKey: "dismissedWelcome") }
    }

    var showsMenuBarIcon: Bool {
        get { defaults.bool(forKey: "showsMenuBarIcon") }
        nonmutating set { defaults.set(newValue, forKey: "showsMenuBarIcon") }
    }

    var automaticallyCheckForUpdates: Bool {
        get { defaults.bool(forKey: "automaticallyCheckForUpdates") }
        nonmutating set { defaults.set(newValue, forKey: "automaticallyCheckForUpdates") }
    }

    var appearance: FolderitAppearance {
        get { defaults.string(forKey: "appearance").flatMap(FolderitAppearance.init(rawValue:)) ?? .system }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "appearance") }
    }

    var searchOverlayPosition: SearchOverlayPosition {
        get { defaults.string(forKey: "searchOverlayPosition").flatMap(SearchOverlayPosition.init(rawValue:)) ?? .vertical }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "searchOverlayPosition") }
    }

    var pinnedDirectories: [URL] {
        get {
            (defaults.stringArray(forKey: "pinnedDirectories") ?? []).map {
                URL(fileURLWithPath: $0, isDirectory: true)
            }
        }
        nonmutating set {
            defaults.set(newValue.map { $0.standardizedFileURL.path }, forKey: "pinnedDirectories")
        }
    }
}
