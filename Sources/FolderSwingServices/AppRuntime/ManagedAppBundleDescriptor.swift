import Foundation

public enum ManagedAppBundleDescriptor {
    public static let appName = "FolderSwing"
    public static let bundleIdentifier = "com.lcc.FolderSwing"
    public static let executableName = "FolderSwingApp"
    public static let allowDirectExecutionEnvironmentKey = "FOLDERSWING_ALLOW_UNBUNDLED_LAUNCH"
    public static let stableBundleRelativePath = "Applications/\(appName).app"
    public static let appleEventsUsageDescription =
        "FolderSwing needs Finder Automation permission to read Finder’s current folder as a recommendation."

    public static func shouldRelaunchCurrentProcess(
        bundleURL: URL,
        bundleIdentifier currentBundleIdentifier: String?,
        environment: [String: String]
    ) -> Bool {
        if environment[allowDirectExecutionEnvironmentKey] == "1" {
            return false
        }

        return bundleURL.pathExtension.lowercased() != "app"
            || currentBundleIdentifier?.isEmpty != false
            || currentBundleIdentifier != bundleIdentifier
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
            "CFBundleName": appName,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            "NSAppleEventsUsageDescription": appleEventsUsageDescription,
        ]
    }
}
