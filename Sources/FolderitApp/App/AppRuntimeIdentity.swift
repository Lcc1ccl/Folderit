import AppKit
import FolderitDomain
import FolderitServices
import Foundation

enum AppRuntimeIdentity {
    private static let relaunchFlag = "FOLDERIT_RUNNING_FROM_STABLE_BUNDLE"
    #if DEBUG
    private static let previewOverlayFlag = "FOLDERIT_PREVIEW_OVERLAY"
    #endif

    static func relaunchBundledAppIfNeeded() throws -> Bool {
        guard Bundle.main.bundleURL.pathExtension.lowercased() != "app" else { return false }
        let environment = ProcessInfo.processInfo.environment
        #if DEBUG
        if shouldPreviewOverlay(environment: environment) { return false }
        #endif
        guard !isRunningFromStableBundle(environment: environment),
              ManagedAppBundleDescriptor.shouldRelaunchCurrentProcess(
                bundleURL: Bundle.main.bundleURL, bundleIdentifier: Bundle.main.bundleIdentifier,
                environment: environment
              ) else { return false }

        let appURL = ManagedAppBundleDescriptor.stableAppBundleURL()
        guard let executable = Bundle.main.executableURL else {
            throw CocoaError(.executableNotLoadable)
        }
        let project = try resourceRoot(executable: executable,
                                       directory: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        try prepareDevelopmentBundle(at: appURL, executable: executable, projectRoot: project)
        // LaunchServices reuses a running copy when the developer reopens it.
        try run("/usr/bin/open", [appURL.path], environment: bundledAppEnvironment(from: environment))
        return true
    }

    /// SwiftPM may launch the product from a subdirectory or via --package-path.
    /// Walk up from the binary first so two open checkouts use their own artwork.
    static func resourceRoot(executable: URL, directory: URL) throws -> URL {
        for base in [executable.deletingLastPathComponent(), directory] {
            var root = base.standardizedFileURL
            while root.path != "/" {
                if FileManager.default.fileExists(atPath: root.appendingPathComponent("Package.swift").path),
                   FileManager.default.fileExists(atPath: root.appendingPathComponent("scripts/resources/Guide").path) {
                    return root
                }
                root.deleteLastPathComponent()
            }
        }
        throw CocoaError(.fileNoSuchFile, userInfo: [
            NSLocalizedDescriptionKey: FolderitLanguage.current.text("error.guideAssetsMissing")
        ])
    }

    /// Install into a dedicated development location. Only swap in the new
    /// bundle after its executable, metadata and signature have been verified.
    static func prepareDevelopmentBundle(at destination: URL, executable: URL, projectRoot: URL) throws {
        let fm = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let temporary = parent.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let app = temporary.appendingPathComponent("Folderit.app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let binaries = contents.appendingPathComponent("MacOS", isDirectory: true)
        let resources = contents.appendingPathComponent("Resources", isDirectory: true)
        try fm.createDirectory(at: temporary, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: temporary) }
        try fm.createDirectory(at: binaries, withIntermediateDirectories: true)
        try fm.createDirectory(at: resources, withIntermediateDirectories: true)
        let executableName = ManagedAppBundleDescriptor.executableName
        try fm.copyItem(at: executable, to: binaries.appendingPathComponent(executableName))
        var plist = ManagedAppBundleDescriptor.infoPlist()
        plist["CFBundleIdentifier"] = ManagedAppBundleDescriptor.developmentBundleIdentifier
        plist["CFBundleDisplayName"] = "Folderit Dev"
        let icon = projectRoot.appendingPathComponent("scripts/artwork/Folderit.icns")
        try fm.copyItem(at: icon, to: resources.appendingPathComponent(icon.lastPathComponent))
        plist["CFBundleIconFile"] = icon.lastPathComponent
        let guide = resources.appendingPathComponent("Guide", isDirectory: true)
        try fm.createDirectory(at: guide, withIntermediateDirectories: true)
        for name in [
            "FinderToPanel.mp4", "stage-1.png", "stage-2.png", "stage-3.png", "completed.png",
            "FinderSearch.mp4", "finder-stage-1.png", "finder-stage-2.png", "finder-stage-3.png", "finder-completed.png",
        ] {
            let source = projectRoot.appendingPathComponent("scripts/resources/Guide").appendingPathComponent(name)
            try fm.copyItem(at: source, to: guide.appendingPathComponent(name))
        }
        let localizationRoot = projectRoot.appendingPathComponent("Sources/FolderitDomain/Resources")
        for language in ManagedAppBundleDescriptor.localizations {
            let name = "\(language).lproj"
            let source = localizationRoot.appendingPathComponent(name, isDirectory: true)
            let target = resources.appendingPathComponent(name, isDirectory: true)
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            for table in ["Localizable.strings", "InfoPlist.strings"] {
                try fm.copyItem(at: source.appendingPathComponent(table), to: target.appendingPathComponent(table))
            }
        }
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"), options: .atomic)
        try run("/usr/bin/codesign", ["--force", "--sign", "-", "--timestamp=none", app.path])
        try run("/usr/bin/codesign", ["--verify", "--strict", app.path])
        if fm.fileExists(atPath: destination.path) {
            guard Bundle(url: destination)?.bundleIdentifier == ManagedAppBundleDescriptor.developmentBundleIdentifier else {
                throw CocoaError(.fileWriteFileExists, userInfo: [NSFilePathErrorKey: destination.path])
            }
            _ = try fm.replaceItemAt(destination, withItemAt: app, options: [.usingNewMetadataOnly])
        } else {
            try fm.moveItem(at: app, to: destination)
        }
    }

    private static func run(_ path: String, _ arguments: [String], environment: [String: String]? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = environment
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "Folderit.Development", code: Int(process.terminationStatus), userInfo: [
                NSLocalizedDescriptionKey: "\(path) exited with status \(process.terminationStatus)."
            ])
        }
    }

    static func stableBundleDisplayPath() -> String {
        if Bundle.main.bundleURL.pathExtension == "app" { return Bundle.main.bundleURL.path }
        return ManagedAppBundleDescriptor.stableAppBundleURL().path
    }

    static func revealStableAppBundleInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: stableBundleDisplayPath())])
    }

    static func isRunningFromStableBundle(environment: [String: String]) -> Bool {
        environment[relaunchFlag] == "1"
    }

    #if DEBUG
    static func shouldPreviewOverlay(environment: [String: String], bundleURL: URL = Bundle.main.bundleURL) -> Bool {
        bundleURL.pathExtension.lowercased() != "app"
            && !isRunningFromStableBundle(environment: environment)
            && environment[previewOverlayFlag] == "1"
    }
    #endif

    static func bundledAppEnvironment(from source: [String: String]) -> [String: String] {
        var environment = source
        #if DEBUG
        environment.removeValue(forKey: previewOverlayFlag)
        #endif
        environment[relaunchFlag] = "1"
        return environment
    }
}
