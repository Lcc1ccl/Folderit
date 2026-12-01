import Foundation

/// System permissions and login-item registration are always read from macOS.
struct AppPreferences {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["automaticallyNavigate": true])
    }

    var automaticallyNavigate: Bool {
        get { defaults.bool(forKey: "automaticallyNavigate") }
        nonmutating set { defaults.set(newValue, forKey: "automaticallyNavigate") }
    }

    var dismissedWelcome: Bool {
        get { defaults.bool(forKey: "dismissedWelcome") }
        nonmutating set { defaults.set(newValue, forKey: "dismissedWelcome") }
    }
}
