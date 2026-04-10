import AppKit
import Foundation

enum AppRuntimeIdentity {
    private static let bundleIdentifier = "com.lcc.FolderSwing"
    private static let appName = "FolderSwing"
    private static let relaunchFlag = "FOLDERSWING_RUNNING_FROM_STABLE_BUNDLE"
    private static let launchServicesRegisterURL = URL(
        fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    )

    static func relaunchBundledAppIfNeeded() -> Bool {
        guard ProcessInfo.processInfo.environment[relaunchFlag] != "1" else {
            return false
        }

        let mainBundle = Bundle.main
        guard mainBundle.bundleURL.pathExtension != "app" || mainBundle.bundleIdentifier == nil else {
            return false
        }

        guard let executableURL = Bundle.main.executableURL else {
            return false
        }

        do {
            let appURL = try stableAppBundleURL()
            try installBundle(at: appURL, executableURL: executableURL)
            try adHocSignBundleIfPossible(at: appURL)
            registerBundleIfPossible(at: appURL)
            try launchBundledApp(at: appURL)
            return true
        } catch {
            fputs("FolderSwing bundling bootstrap failed: \(error)\n", stderr)
            return false
        }
    }

    static func stableAppBundleURL() throws -> URL {
        let homeApplications = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: homeApplications, withIntermediateDirectories: true)
        return homeApplications.appendingPathComponent("\(appName).app", isDirectory: true)
    }

    private static func installBundle(at appURL: URL, executableURL: URL) throws {
        let contentsURL = appURL.appendingPathComponent("Contents", isDirectory: true)
        let macOSURL = contentsURL.appendingPathComponent("MacOS", isDirectory: true)
        let executableBundleURL = macOSURL.appendingPathComponent("FolderSwingApp", isDirectory: false)
        let infoPlistURL = contentsURL.appendingPathComponent("Info.plist", isDirectory: false)
        let fileManager = FileManager.default

        try fileManager.createDirectory(at: macOSURL, withIntermediateDirectories: true)

        if fileManager.fileExists(atPath: executableBundleURL.path) {
            try fileManager.removeItem(at: executableBundleURL)
        }
        try fileManager.copyItem(at: executableURL, to: executableBundleURL)

        let infoPlist: [String: Any] = [
            "CFBundleDevelopmentRegion": "en",
            "CFBundleDisplayName": appName,
            "CFBundleExecutable": "FolderSwingApp",
            "CFBundleIdentifier": bundleIdentifier,
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": appName,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            "NSAppleEventsUsageDescription": "FolderSwing needs Finder Automation permission to read Finder’s current folder as a recommendation.",
        ]
        let infoData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
        try infoData.write(to: infoPlistURL, options: .atomic)
    }

    private static func adHocSignBundleIfPossible(at appURL: URL) throws {
        let codesignURL = URL(fileURLWithPath: "/usr/bin/codesign")
        guard FileManager.default.isExecutableFile(atPath: codesignURL.path) else {
            return
        }

        let process = Process()
        process.executableURL = codesignURL
        process.arguments = ["--force", "--deep", "--sign", "-", "--timestamp=none", appURL.path]

        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw BootstrapError.codesignFailed(process.terminationStatus)
        }
    }

    private static func registerBundleIfPossible(at appURL: URL) {
        guard FileManager.default.isExecutableFile(atPath: launchServicesRegisterURL.path) else {
            return
        }

        let process = Process()
        process.executableURL = launchServicesRegisterURL
        process.arguments = ["-f", appURL.path]
        try? process.run()
    }

    static func stableBundleDisplayPath() -> String {
        (try? stableAppBundleURL()).map(\.path) ?? "~/Applications/\(appName).app"
    }

    private static func launchBundledApp(at appURL: URL) throws {
        var environment = ProcessInfo.processInfo.environment
        environment[relaunchFlag] = "1"

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.createsNewApplicationInstance = true
        configuration.environment = environment

        let launchState = LaunchState()
        let semaphore = DispatchSemaphore(value: 0)

        NSWorkspace.shared.openApplication(at: appURL, configuration: configuration) { _, error in
            launchState.error = error
            semaphore.signal()
        }

        semaphore.wait()
        if let launchError = launchState.error {
            throw launchError
        }
    }
}

private enum BootstrapError: Error {
    case codesignFailed(Int32)
}

private final class LaunchState: @unchecked Sendable {
    var error: Error?
}
