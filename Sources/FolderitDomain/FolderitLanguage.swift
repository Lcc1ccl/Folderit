import Foundation

package enum FolderitLanguage: String, CaseIterable, Sendable {
    case system
    case simplifiedChinese = "zh-Hans"
    case english = "en"
    case korean = "ko"
    case japanese = "ja"
    case spanish = "es"
    case portuguese = "pt"

    package static let preferenceKey = "interfaceLanguage"
    package static let supported = allCases.filter { $0 != .system }

    package static func selection(in defaults: UserDefaults) -> Self {
        defaults.string(forKey: preferenceKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    package static var current: Self { selection(in: .standard).resolved() }

    package func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> Self {
        guard self == .system else { return self }
        let match = Bundle.preferredLocalizations(from: Self.supported.map(\.rawValue),
                                                  forPreferences: preferredLanguages + [Self.english.rawValue]).first
        return match.flatMap(Self.init(rawValue:)) ?? .english
    }

    package func optionTitle(in language: Self) -> String {
        switch self {
        case .system: language.text("settings.language.system")
        case .simplifiedChinese: "简体中文"
        case .english: "English"
        case .korean: "한국어"
        case .japanese: "日本語"
        case .spanish: "Español"
        case .portuguese: "Português"
        }
    }

    package func text(_ key: String, _ arguments: CVarArg...) -> String {
        let bundle = resolved().resourceBundle
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }

    package var resourceBundle: Bundle {
        guard let bundle = Self.localizedBundles[self] else {
            preconditionFailure("Folderit is missing the \(rawValue) localization bundle.")
        }
        return bundle
    }

    private static let localizedBundles: [Self: Bundle] = {
        // The assembled app and the SwiftPM product use the same .lproj resources.
        let main = Bundle.main
        let resources = main.bundleURL.pathExtension == "app" && main.executableURL?.lastPathComponent == "FolderitApp"
            ? main : Bundle.module
        return Dictionary(uniqueKeysWithValues: supported.compactMap { language in
            let url = resources.resourceURL?.appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
            return url.flatMap(Bundle.init(url:)).map { (language, $0) }
        })
    }()
}
