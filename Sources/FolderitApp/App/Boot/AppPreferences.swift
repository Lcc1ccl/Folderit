import FolderitDomain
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
            "showsAutoNavigationEcho": true,
            "doubleTapOptionEnabled": true,
            "finderTypeSearch": true,
            "showsMenuBarIcon": true,
            "automaticallyCheckForUpdates": true,
            "glassTransparency": 0.65,
            "overlayHorizontalPlacement": OverlayHorizontalPlacement.leading.rawValue,
        ])
    }

    var automaticallyNavigate: Bool {
        get { defaults.bool(forKey: "automaticallyNavigate") }
        nonmutating set { defaults.set(newValue, forKey: "automaticallyNavigate") }
    }

    var showsAutoNavigationEcho: Bool {
        get { defaults.bool(forKey: "showsAutoNavigationEcho") }
        nonmutating set { defaults.set(newValue, forKey: "showsAutoNavigationEcho") }
    }

    var doubleTapOptionEnabled: Bool {
        get { defaults.bool(forKey: "doubleTapOptionEnabled") }
        nonmutating set { defaults.set(newValue, forKey: "doubleTapOptionEnabled") }
    }

    var finderTypeSearch: Bool {
        get { defaults.bool(forKey: "finderTypeSearch") }
        nonmutating set { defaults.set(newValue, forKey: "finderTypeSearch") }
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

    var glassTransparency: Double {
        get {
            guard defaults.object(forKey: "glassTransparency") != nil else { return 0.65 }
            return min(max(defaults.double(forKey: "glassTransparency"), 0), 1)
        }
        nonmutating set { defaults.set(min(max(newValue, 0), 1), forKey: "glassTransparency") }
    }

    var overlayHorizontalPlacement: OverlayHorizontalPlacement {
        get {
            defaults.string(forKey: "overlayHorizontalPlacement")
                .flatMap(OverlayHorizontalPlacement.init(rawValue:)) ?? .leading
        }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "overlayHorizontalPlacement") }
    }

    var language: FolderitLanguage {
        get { FolderitLanguage.selection(in: defaults) }
        nonmutating set { defaults.set(newValue.rawValue, forKey: FolderitLanguage.preferenceKey) }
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
