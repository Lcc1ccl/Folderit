import FolderitDomain
import FolderitServices
import Foundation

@MainActor
final class SoftwareUpdateController {
    var onStateChanged: ((SoftwareUpdateState) -> Void)?

    private struct Configuration {
        let app: URL
        let installer: URL
        let feed: FolderitUpdateFeed
        let updates: URL
        let rollback: URL
        let build: Int

        init?(bundle: Bundle) {
            let files = FileManager.default
            let home = files.homeDirectoryForCurrentUser
            let app = bundle.bundleURL.resolvingSymlinksInPath()
            let appDirectories = [home.appendingPathComponent("Applications"), URL(fileURLWithPath: "/Applications")]
            let installer = app.appendingPathComponent("Contents/Helpers/FolderitUpdateInstaller")
            guard bundle.bundleIdentifier == ManagedAppBundleDescriptor.bundleIdentifier,
                  appDirectories.contains(where: { $0.resolvingSymlinksInPath().path == app.deletingLastPathComponent().path }),
                  let value = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                  let build = Int(value), build > 0, files.isExecutableFile(atPath: installer.path) else { return nil }

            let support = home.appendingPathComponent("Library/Application Support/Folderit", isDirectory: true)
            let updates = support.appendingPathComponent("Updates", isDirectory: true)
            let manifest: URL
            if let address = bundle.object(forInfoDictionaryKey: "FolderitUpdateFeedURL") as? String {
                guard let url = URL(string: address), url.scheme == "https", url.host != nil else { return nil }
                manifest = url
            } else if bundle.object(forInfoDictionaryKey: "FolderitLocalUpdates") as? Bool == true {
                manifest = updates.appendingPathComponent("Current/release.json")
            } else {
                return nil
            }
            self.app = app
            self.installer = installer
            self.feed = FolderitUpdateFeed(manifestURL: manifest)
            self.updates = updates
            self.rollback = support.appendingPathComponent("Rollback/Folderit-previous.zip")
            self.build = build
        }

        var failureLog: URL { updates.appendingPathComponent("last-install-error.txt") }
    }

    private let configuration = Configuration(bundle: .main)
    private var scheduledCheck: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    private var installer: Process?
    private var release: FolderitRelease?
    private var state: SoftwareUpdateState = .unavailable {
        didSet { onStateChanged?(state) }
    }

    func start(automatic: Bool) {
        guard let configuration else {
            state = .unavailable
            return
        }
        if let message = installFailure(configuration) {
            state = .failed(message)
        } else {
            state = .idle
        }
        setAutomatic(automatic, checkNow: state == .idle)
    }

    func setAutomatic(_ enabled: Bool, checkNow: Bool = true) {
        scheduledCheck?.cancel()
        scheduledCheck = nil
        guard enabled, configuration != nil else { return }
        if checkNow { check() }
        scheduledCheck = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(86_400)) } catch { return }
                self?.check()
            }
        }
    }

    func check() {
        guard let configuration, operation == nil, installer == nil else { return }
        state = .checking
        release = nil
        operation = Task { [weak self] in
            guard let self else { return }
            defer { operation = nil }
            do {
                let item = try await configuration.feed.check(installedBuild: configuration.build)
                try Task.checkCancellation()
                release = item
                state = item.map { .available(version: $0.version, build: $0.build) } ?? .current
            } catch is CancellationError {
                return
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    func install() {
        guard let configuration, let release, operation == nil, installer == nil else { return }
        state = .downloading
        operation = Task { [weak self] in
            guard let self else { return }
            defer { operation = nil }
            var staged: URL?
            do {
                staged = try await configuration.feed.stage(release, under: configuration.updates)
                try Task.checkCancellation()
                guard let staged else { return }
                try launchInstaller(staged: staged, configuration: configuration)
                state = .installing
            } catch {
                if let staged {
                    do { try FileManager.default.removeItem(at: staged.deletingLastPathComponent()) }
                    catch { state = .failed(error.localizedDescription); return }
                }
                if !Task.isCancelled { state = .failed(error.localizedDescription) }
            }
        }
    }

    func stop() {
        scheduledCheck?.cancel()
        operation?.cancel()
    }

    private func launchInstaller(staged: URL, configuration: Configuration) throws {
        try FileManager.default.createDirectory(at: configuration.rollback.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = configuration.installer
        process.arguments = [staged.path, configuration.app.path, configuration.rollback.path, "--from-app"]
        process.terminationHandler = { [weak self] result in
            let failed = result.terminationReason != .exit || result.terminationStatus != 0
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.installer = nil
                if failed {
                    self.state = .failed(self.installFailure(configuration) ?? FolderitLanguage.current.text("update.installFailed"))
                }
            }
        }
        try process.run()
        installer = process
    }

    private func installFailure(_ configuration: Configuration) -> String? {
        guard FileManager.default.fileExists(atPath: configuration.failureLog.path) else { return nil }
        do {
            let message = try String(contentsOf: configuration.failureLog, encoding: .utf8)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return message.isEmpty ? nil : String(message.prefix(500))
        } catch {
            return FolderitLanguage.current.text("update.readFailure", error.localizedDescription)
        }
    }
}
