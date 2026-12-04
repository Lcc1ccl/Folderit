import FolderitDomain
import Foundation

public enum ManagedAppBundleDescriptor {
    public static let appName = "Folderit"
    public static let bundleIdentifier = "com.lcc.Folderit"
    public static let executableName = "FolderitApp"
    public static let allowDirectExecutionEnvironmentKey = "FOLDERIT_ALLOW_UNBUNDLED_LAUNCH"
    public static let developmentBundleIdentifier = bundleIdentifier + ".Development"
    public static let stableBundleRelativePath = "Library/Application Support/Folderit/Development/\(appName).app"
    public static let appleEventsUsageDescription =
        "Folderit needs Finder Automation permission to find the folder you last used and show open folders in file dialogs."
    package static let localizations = FolderitLanguage.supported.map(\.rawValue)

    public static func shouldRelaunchCurrentProcess(
        bundleURL: URL,
        bundleIdentifier currentBundleIdentifier: String?,
        environment: [String: String]
    ) -> Bool {
        if environment[allowDirectExecutionEnvironmentKey] == "1" {
            return false
        }

        return bundleURL.pathExtension.lowercased() != "app"
            || (currentBundleIdentifier != bundleIdentifier && currentBundleIdentifier != developmentBundleIdentifier)
    }

    public static func stableAppBundleURL(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        homeDirectory.appendingPathComponent(stableBundleRelativePath, isDirectory: true)
    }

    public static func infoPlist() -> [String: Any] {
        [
            "CFBundleDevelopmentRegion": "en",
            "CFBundleDisplayName": appName,
            "CFBundleExecutable": executableName,
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleLocalizations": localizations,
            "CFBundleName": appName,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0.0",
            "CFBundleVersion": "4",
            "LSApplicationCategoryType": "public.app-category.utilities",
            "LSMinimumSystemVersion": "14.0",
            "LSUIElement": true,
            "NSAppleEventsUsageDescription": appleEventsUsageDescription,
        ]
    }
}
