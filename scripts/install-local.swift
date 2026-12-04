import AppKit
import CryptoKit
import Darwin

private let folderitID = "com.lcc.Folderit"
private let files = FileManager.default

private struct UpdateError: LocalizedError {
    let message: String
    let recoveryArchive: URL?
    let diagnosticWritten: Bool

    init(_ message: String, recoveryArchive: URL? = nil, diagnosticWritten: Bool = false) {
        self.message = message
        self.recoveryArchive = recoveryArchive
        self.diagnosticWritten = diagnosticWritten
    }

    var errorDescription: String? { message }
}

private struct FileIdentity: Equatable {
    let device: dev_t
    let inode: ino_t
    let kind: mode_t
    let owner: uid_t

    init(_ status: stat) {
        device = status.st_dev
        inode = status.st_ino
        kind = status.st_mode & mode_t(S_IFMT)
        owner = status.st_uid
    }
}

private struct SignedApp: Equatable {
    let executableHash: SHA256.Digest
    let build: Int
    let isAdHoc: Bool
    let team: String?
    let authority: String?
}

private func canonicalEndpoint(_ path: String, extension expectedExtension: String) throws -> URL {
    guard path.hasPrefix("/") else { throw UpdateError("Expected an absolute path (\(path)).") }
    let url = URL(fileURLWithPath: path).standardizedFileURL
    guard url.pathExtension.lowercased() == expectedExtension else {
        throw UpdateError("Expected a .\(expectedExtension) path (\(path)).")
    }
    // Resolve aliases in the parent. lstat below must still see the actual leaf.
    return url.deletingLastPathComponent().resolvingSymlinksInPath()
        .appendingPathComponent(url.lastPathComponent, isDirectory: expectedExtension == "app")
}

private func identity(at url: URL) throws -> FileIdentity? {
    var status = stat()
    if lstat(url.path, &status) == 0 { return FileIdentity(status) }
    let code = errno
    if code == ENOENT { return nil }
    throw UpdateError("Could not inspect \(url.path) (\(String(cString: strerror(code)))).")
}

@MainActor
private struct AppInstall {
    private let updates: URL
    private let updatesIdentity: FileIdentity
    private let download: URL
    private let downloadIdentity: FileIdentity

    init(stagedPath: String, rollbackPath: String) throws {
        let staged = URL(fileURLWithPath: stagedPath).standardizedFileURL
        let rollback = URL(fileURLWithPath: rollbackPath).standardizedFileURL
        let rollbackDirectory = rollback.deletingLastPathComponent()
        let root = rollbackDirectory.deletingLastPathComponent()
        let updates = root.appendingPathComponent("Updates", isDirectory: true)
        let download = staged.deletingLastPathComponent()
        let downloadName = download.lastPathComponent
        guard stagedPath.hasPrefix("/"), rollbackPath.hasPrefix("/"),
              let support = files.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              root.deletingLastPathComponent().resolvingSymlinksInPath().path == support.resolvingSymlinksInPath().path,
              root.lastPathComponent == "Folderit", rollbackDirectory.lastPathComponent == "Rollback",
              rollback.pathExtension == "zip", staged.lastPathComponent == "Folderit.app",
              download.deletingLastPathComponent().path == updates.path,
              downloadName.hasPrefix("download-"),
              UUID(uuidString: String(downloadName.dropFirst("download-".count))) != nil else {
            throw UpdateError("Expected the staged download and rollback ZIP in Folderit's Application Support directories.")
        }
        _ = try Self.ownedDirectory(root)
        _ = try Self.ownedDirectory(rollbackDirectory)
        updatesIdentity = try Self.ownedDirectory(updates)
        downloadIdentity = try Self.ownedDirectory(download)
        self.updates = updates
        self.download = download
    }

    private static func ownedDirectory(_ directory: URL) throws -> FileIdentity {
        guard let info = try identity(at: directory), info.kind == mode_t(S_IFDIR), info.owner == geteuid() else {
            throw UpdateError("Expected a Folderit directory owned by this user at \(directory.path).")
        }
        return info
    }

    private func diagnosticFile() throws -> (url: URL, exists: Bool) {
        guard try identity(at: updates) == updatesIdentity else {
            throw UpdateError("Folderit's Updates directory changed while installing.")
        }
        let file = updates.appendingPathComponent("last-install-error.txt")
        guard let info = try identity(at: file) else { return (file, false) }
        guard info.kind == mode_t(S_IFREG), info.owner == geteuid() else {
            throw UpdateError("Expected an install diagnostic file owned by this user at \(file.path).")
        }
        return (file, true)
    }

    func clearDiagnostic() throws {
        let (file, exists) = try diagnosticFile()
        if exists { try files.removeItem(at: file) }
    }

    @discardableResult
    func recordFailure(_ message: String) -> Bool {
        do {
            let file = try diagnosticFile().url
            try Data((message + "\n").utf8).write(to: file, options: .atomic)
            return true
        } catch {
            FileHandle.standardError.write(Data("Could not write the install diagnostic.\n\(error.localizedDescription)\n".utf8))
            return false
        }
    }

    func cleanDownload() {
        do {
            guard try identity(at: updates) == updatesIdentity else {
                throw UpdateError("Folderit's Updates directory changed while installing.")
            }
            guard let current = try identity(at: download) else { return }
            guard current == downloadIdentity else {
                throw UpdateError("Folderit's download directory changed while installing.")
            }
            try files.removeItem(at: download)
        } catch {
            FileHandle.standardError.write(Data("Could not clean \(download.path).\n\(error.localizedDescription)\n".utf8))
        }
    }
}

private func run(_ executable: String, _ arguments: [String]) throws -> String {
    let process = Process()
    let executableURL = URL(fileURLWithPath: executable)
    process.executableURL = executableURL
    process.arguments = arguments
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    try process.run()
    let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
    process.waitUntilExit()
    guard process.terminationReason == .exit, process.terminationStatus == 0 else {
        throw UpdateError("\(executableURL.lastPathComponent) failed (\(process.terminationStatus)).\n\(output)")
    }
    return output
}

private func verifySignature(at app: URL, requirement: String = "identifier \"\(folderitID)\"") throws {
    _ = try run("/usr/bin/codesign", [
        "--verify", "--all-architectures", "--strict", "--deep", "-R", "=\(requirement)", app.path,
    ])
}

private func inspectApp(at app: URL) throws -> SignedApp {
    guard try identity(at: app)?.kind == mode_t(S_IFDIR) else {
        throw UpdateError("Expected an app directory at \(app.path).")
    }
    try verifySignature(at: app)
    let plist = app.appendingPathComponent("Contents/Info.plist")
    let contents = try PropertyListSerialization.propertyList(from: Data(contentsOf: plist), format: nil)
    guard let info = contents as? [String: Any], info["CFBundleIdentifier"] as? String == folderitID,
          let buildString = info["CFBundleVersion"] as? String, let build = Int(buildString), build > 0,
          let executable = info["CFBundleExecutable"] as? String,
          !executable.isEmpty, executable != ".", executable != "..", !executable.contains("/") else {
        throw UpdateError("Invalid Folderit bundle metadata at \(app.path).")
    }
    let executableURL = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
        .appendingPathComponent(executable)
    let digest = SHA256.hash(data: try Data(contentsOf: executableURL, options: .mappedIfSafe))
    let details = try run("/usr/bin/codesign", ["-d", "--verbose=4", app.path]).components(separatedBy: .newlines)
    func field(_ name: String) -> String? {
        let prefix = "\(name)="
        return details.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }
    return SignedApp(
        executableHash: digest,
        build: build,
        isAdHoc: field("Signature") == "adhoc",
        team: field("TeamIdentifier"),
        authority: field("Authority")
    )
}

private func designatedRequirement(at app: URL) throws -> String {
    let output = try run("/usr/bin/codesign", ["-d", "-r-", app.path])
    let prefix = "designated => "
    guard let line = output.components(separatedBy: .newlines).first(where: { $0.hasPrefix(prefix) }),
          line.count > prefix.count else {
        throw UpdateError("Missing designated requirement at \(app.path).")
    }
    return String(line.dropFirst(prefix.count))
}

private func checkUpdate(
    source: URL, incoming: SignedApp, installed: URL, previous: SignedApp, allowAdHocMigration: Bool
) throws {
    guard !incoming.isAdHoc, let team = incoming.team, team.utf8.count == 10,
          team.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) }),
          let authority = incoming.authority,
          authority.hasPrefix("Apple Development:") || authority.hasPrefix("Developer ID Application:") else {
        throw UpdateError("The update needs an Apple Development or Developer ID Application signature with a team.")
    }
    try verifySignature(
        at: source, requirement: "identifier \"\(folderitID)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
    )
    if previous.isAdHoc {
        guard allowAdHocMigration else {
            throw UpdateError("In-app updates require an installed Folderit with a stable Apple signing identity.")
        }
        return
    }
    guard previous.team == team else {
        throw UpdateError("The installed app and the update have different signing teams.")
    }
    do {
        try verifySignature(at: source, requirement: designatedRequirement(at: installed))
        try verifySignature(at: installed, requirement: designatedRequirement(at: source))
    } catch {
        throw UpdateError("The installed app and the update have incompatible designated requirements.\n\(error.localizedDescription)")
    }
}

@MainActor
private func isInstalledApp(_ app: NSRunningApplication, at installed: URL) -> Bool {
    app.bundleIdentifier == folderitID
        && app.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == installed.path
}

@MainActor
private func runningApps(at installed: URL) -> [NSRunningApplication] {
    NSRunningApplication.runningApplications(withBundleIdentifier: folderitID).filter {
        $0.processIdentifier != getpid() && !$0.isTerminated && isInstalledApp($0, at: installed)
    }
}

@MainActor
private func quit(_ apps: [NSRunningApplication], at installed: URL) async throws {
    for app in apps where !app.isTerminated {
        guard app.terminate() || app.isTerminated else {
            throw UpdateError("Folderit could not quit at \(installed.path).")
        }
    }
    let deadline = ContinuousClock.now + .seconds(8)
    while !runningApps(at: installed).isEmpty {
        guard ContinuousClock.now < deadline else { throw UpdateError("Folderit did not quit at \(installed.path).") }
        try await Task.sleep(for: .milliseconds(100))
    }
}

@MainActor
private func launch(at installed: URL, freshInstance: Bool) async throws {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = false
    configuration.arguments = ["--background"]
    configuration.addsToRecentItems = false
    configuration.allowsRunningApplicationSubstitution = false
    configuration.createsNewApplicationInstance = freshInstance
    configuration.promptsUserIfNeeded = false
    let app = try await NSWorkspace.shared.openApplication(at: installed, configuration: configuration)
    guard app.processIdentifier != getpid(), isInstalledApp(app, at: installed) else {
        throw UpdateError("Launch Services returned an unexpected application for \(installed.path).")
    }
    let deadline = ContinuousClock.now + .seconds(8)
    while !app.isFinishedLaunching && !app.isTerminated && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(100))
    }
    // Catch an immediate startup exit before making the rollback archive current.
    try await Task.sleep(for: .milliseconds(700))
    guard app.isFinishedLaunching, !app.isTerminated else {
        throw UpdateError("Folderit did not finish launching at \(installed.path).")
    }
}

@MainActor
private func recover(
    installed: URL, previous: SignedApp, backupApp: URL,
    incoming: SignedApp, incomingFile: FileIdentity, wasRunning: Bool, freshInstance: Bool
) async throws {
    if let current = try identity(at: installed) {
        // If the replacement was interrupted, the staged inode is sufficient
        // to identify our bundle even when its signature can no longer be read.
        let canReplace = try current == incomingFile || inspectApp(at: installed) == incoming
        if canReplace {
            try await quit(runningApps(at: installed), at: installed)
            _ = try files.replaceItemAt(installed, withItemAt: backupApp, options: .usingNewMetadataOnly)
        }
    } else {
        try files.moveItem(at: backupApp, to: installed)
    }
    guard try inspectApp(at: installed) == previous else {
        throw UpdateError("The app at \(installed.path) does not match the previous Folderit build.")
    }
    if wasRunning, runningApps(at: installed).isEmpty {
        try await launch(at: installed, freshInstance: freshInstance)
    }
}

@MainActor
private func update(_ paths: [String], appInstall: AppInstall?) async throws {
    let source = try canonicalEndpoint(paths[0], extension: "app")
    let installed = try canonicalEndpoint(paths[1], extension: "app")
    let rollback = try canonicalEndpoint(paths[2], extension: "zip")
    let stage = source.deletingLastPathComponent()
    let installedParent = installed.deletingLastPathComponent()
    let rollbackParent = rollback.deletingLastPathComponent()
    guard files.isWritableFile(atPath: installedParent.path), files.isWritableFile(atPath: rollbackParent.path) else {
        throw UpdateError("The install and rollback directories must be writable.")
    }

    let lock = Darwin.open(installedParent.path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
    guard lock >= 0 else { throw UpdateError("Could not open the install directory to lock it.") }
    defer { Darwin.close(lock) }
    guard flock(lock, LOCK_EX | LOCK_NB) == 0 else {
        throw UpdateError("Could not lock the install directory for a local update.")
    }
    try appInstall?.clearDiagnostic()

    guard !source.path.hasPrefix(installed.path + "/"), !installed.path.hasPrefix(source.path + "/"),
          !rollback.path.hasPrefix(source.path + "/"), !rollback.path.hasPrefix(installed.path + "/"),
          let sourceFile = try identity(at: source), sourceFile.kind == mode_t(S_IFDIR),
          let oldFile = try identity(at: installed), oldFile.kind == mode_t(S_IFDIR), sourceFile != oldFile else {
        throw UpdateError("Expected two distinct, nonnested app directories and a separate rollback ZIP.")
    }
    let volume = oldFile.device
    guard sourceFile.device == volume, try identity(at: stage)?.device == volume,
          try identity(at: installedParent)?.device == volume, try identity(at: rollbackParent)?.device == volume else {
        throw UpdateError("Staging, the installed app, and the rollback ZIP must be on the same volume.")
    }
    let lastRollback = try identity(at: rollback)
    guard lastRollback == nil || lastRollback?.kind == mode_t(S_IFREG) else {
        throw UpdateError("The rollback path must point to a regular ZIP (\(rollback.path)).")
    }
    let previous = try inspectApp(at: installed)
    let incoming = try inspectApp(at: source)
    let fromApp = appInstall != nil
    if fromApp, incoming.build <= previous.build {
        throw UpdateError("更新版本必须高于已安装版本。")
    }
    try checkUpdate(
        source: source, incoming: incoming, installed: installed, previous: previous, allowAdHocMigration: !fromApp
    )

    let scratch = stage.appendingPathComponent(".folderit-update-\(UUID().uuidString)", isDirectory: true)
    try files.createDirectory(at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    let archive = scratch.appendingPathComponent("previous.zip")
    let unpacked = scratch.appendingPathComponent("unpacked", isDirectory: true)
    var preserveRecovery = false
    defer {
        if !preserveRecovery, files.fileExists(atPath: scratch.path) {
            do { try files.removeItem(at: scratch) }
            catch { FileHandle.standardError.write(Data("Could not clean \(scratch.path).\n".utf8)) }
        }
    }
    _ = try run("/usr/bin/ditto", ["-c", "-k", "--keepParent", installed.path, archive.path])
    _ = try run("/usr/bin/ditto", ["-x", "-k", archive.path, unpacked.path])
    let backupApp = unpacked.appendingPathComponent(installed.lastPathComponent, isDirectory: true)
    guard try inspectApp(at: backupApp) == previous else {
        throw UpdateError("The unpacked rollback did not match the installed Folderit build.")
    }
    print("Verified recovery archive at \(archive.path)")

    let apps = runningApps(at: installed)
    var replacementStarted = false
    do {
        try await quit(apps, at: installed)
        guard try identity(at: installed) == oldFile, try inspectApp(at: installed) == previous,
              try identity(at: source) == sourceFile, try inspectApp(at: source) == incoming else {
            throw UpdateError("The installed app or staged update changed before replacement.")
        }
        replacementStarted = true
        _ = try files.replaceItemAt(installed, withItemAt: source, options: .usingNewMetadataOnly)
        guard try inspectApp(at: installed) == incoming else {
            throw UpdateError("The app at the install path did not match the staged update.")
        }
        try await launch(at: installed, freshInstance: fromApp)
        guard try identity(at: rollback) == lastRollback else {
            throw UpdateError("The rollback ZIP changed during the update.")
        }
        guard rename(archive.path, rollback.path) == 0 else {
            let code = errno
            throw UpdateError("Could not rotate \(rollback.path) (\(String(cString: strerror(code)))).")
        }
    } catch {
        let updateFailure = "Local update failed.\n\(error.localizedDescription)"
        let diagnosticWritten = appInstall?.recordFailure(updateFailure) ?? false
        do {
            if replacementStarted {
                try await recover(
                    installed: installed, previous: previous, backupApp: backupApp,
                    incoming: incoming, incomingFile: sourceFile, wasRunning: !apps.isEmpty, freshInstance: fromApp
                )
            } else if !apps.isEmpty, runningApps(at: installed).isEmpty {
                guard try inspectApp(at: installed) == previous else {
                    throw UpdateError("Unable to relaunch the previous app after the install path changed.")
                }
                try await launch(at: installed, freshInstance: fromApp)
            }
        } catch {
            preserveRecovery = true
            throw UpdateError(
                "\(updateFailure)\nRecovery failed.\n\(error.localizedDescription)\nVerified recovery archive kept at \(archive.path)",
                recoveryArchive: archive
            )
        }
        throw UpdateError(updateFailure, diagnosticWritten: diagnosticWritten)
    }

    print("Updated \(installed.path)")
    print("Rollback ZIP \(rollback.path)")
}

let paths = Array(CommandLine.arguments.dropFirst())
let fromApp = paths.count == 4 && paths[3] == "--from-app"
guard paths.count == 3 || fromApp else {
    FileHandle.standardError.write(Data("Usage: install-local STAGED.app INSTALLED.app ROLLBACK.zip [--from-app]\n".utf8))
    exit(2)
}
private var appInstall: AppInstall?
do {
    if fromApp { appInstall = try AppInstall(stagedPath: paths[0], rollbackPath: paths[2]) }
    try await update(paths, appInstall: appInstall)
    appInstall?.cleanDownload()
} catch {
    FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
    let failure = error as? UpdateError
    if failure?.diagnosticWritten != true {
        appInstall?.recordFailure(error.localizedDescription)
    }
    if failure?.recoveryArchive != nil { exit(3) }
    appInstall?.cleanDownload()
    exit(1)
}
