import CryptoKit
import FolderitDomain
import Foundation

public struct FolderitRelease: Codable, Equatable, Sendable {
    public let version: String
    public let build: Int
    public let archive: String
    public let sha256: String

    public init(version: String, build: Int, archive: String, sha256: String) {
        self.version = version
        self.build = build
        self.archive = archive
        self.sha256 = sha256
    }
}

public struct FolderitUpdateFeed: Sendable {
    private static let manifestLimit = 16 * 1024
    private static let archiveLimit = 128 * 1024 * 1024
    private static let extractedLimit = 512 * 1024 * 1024
    private static let archiveEntryLimit = 4_096
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 120
        return URLSession(configuration: configuration)
    }()

    private let manifestURL: URL

    public init(manifestURL: URL) {
        self.manifestURL = manifestURL
    }

    public func check(installedBuild: Int) async throws -> FolderitRelease? {
        let data: Data
        do {
            data = try await Self.read(manifestURL, limit: Self.manifestLimit)
        } catch let error as CocoaError where manifestURL.isFileURL
            && (error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile) {
            return nil
        }
        let release: FolderitRelease
        do {
            release = try JSONDecoder().decode(FolderitRelease.self, from: data)
        } catch {
            throw FeedError.invalidManifest
        }
        _ = try archiveURL(for: release)
        return release.build > installedBuild ? release : nil
    }

    /// Stages metadata-checked files. The installer checks the code signature before replacing the app.
    public func stage(_ release: FolderitRelease, under updatesDirectory: URL) async throws -> URL {
        let source = try archiveURL(for: release)
        let data = try await Self.read(source, limit: Self.archiveLimit)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == release.sha256.lowercased() else { throw FeedError.checksumMismatch }
        try Task.checkCancellation()

        let files = FileManager.default
        try files.createDirectory(at: updatesDirectory, withIntermediateDirectories: true)
        let destination = updatesDirectory.appendingPathComponent("download-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: destination, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let archive = destination.appendingPathComponent("update.zip")
            let unpacked = destination.appendingPathComponent("unpacked", isDirectory: true)
            try files.createDirectory(at: unpacked, withIntermediateDirectories: false)
            try data.write(to: archive, options: .withoutOverwriting)
            try await Self.extract(archive, into: unpacked)
            let app = try Self.checkStagedApp(in: unpacked, release: release)
            let stagedApp = destination.appendingPathComponent(app.lastPathComponent, isDirectory: true)
            try files.moveItem(at: app, to: stagedApp)
            try files.removeItem(at: unpacked)
            try files.removeItem(at: archive)
            try Task.checkCancellation()
            return stagedApp
        } catch {
            do {
                try files.removeItem(at: destination)
            } catch let cleanupError {
                throw FeedError.cleanup(error.localizedDescription, cleanupError.localizedDescription)
            }
            throw error
        }
    }

    private func archiveURL(for release: FolderitRelease) throws -> URL {
        guard release.build > 0, !release.version.isEmpty, release.version.utf8.count <= 64,
            release.version.utf8.allSatisfy(Self.isNameByte),
            release.sha256.utf8.count == 64,
            release.sha256.lowercased().utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
            !release.archive.isEmpty, release.archive.utf8.count <= 2_048
        else {
            throw FeedError.invalidManifest
        }

        if manifestURL.isFileURL {
            guard release.archive.lowercased().hasSuffix(".zip"), release.archive.utf8.allSatisfy(Self.isNameByte)
            else { throw FeedError.invalidArchiveURL }
            let parent = manifestURL.deletingLastPathComponent().resolvingSymlinksInPath()
            let archive = parent.appendingPathComponent(release.archive).resolvingSymlinksInPath()
            guard archive.deletingLastPathComponent().path == parent.path else { throw FeedError.invalidArchiveURL }
            return archive
        }

        guard Self.isHTTPS(manifestURL),
            let archive = URL(string: release.archive, relativeTo: manifestURL)?.absoluteURL,
            Self.isHTTPS(archive)
        else { throw FeedError.invalidArchiveURL }
        return archive
    }

    private static func isNameByte(_ byte: UInt8) -> Bool {
        (48...57).contains(byte) || (65...90).contains(byte) || (97...122).contains(byte)
            || byte == 45 || byte == 46 || byte == 95
    }

    private static func isHTTPS(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false && url.user == nil && url.password == nil
    }

    private static func read(_ url: URL, limit: Int) async throws -> Data {
        if url.isFileURL { return try readFile(url, limit: limit) }
        guard isHTTPS(url) else { throw FeedError.invalidSource }
        let (bytes, response) = try await session.bytes(from: url)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, let finalURL = http.url, isHTTPS(finalURL)
        else { throw FeedError.invalidSource }
        guard http.statusCode == 200 else { throw FeedError.http(http.statusCode) }
        guard http.expectedContentLength <= Int64(limit) else { throw FeedError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw FeedError.tooLarge }
            data.append(byte)
        }
        return data
    }

    private static func readFile(_ url: URL, limit: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw FeedError.invalidSource }
        if let size = values.fileSize, size > limit { throw FeedError.tooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        var data = Data()
        while let chunk = try handle.read(upToCount: min(64 * 1024, limit - data.count + 1)), !chunk.isEmpty {
            try Task.checkCancellation()
            data.append(chunk)
            guard data.count <= limit else { throw FeedError.tooLarge }
        }
        try handle.close()
        return data
    }

    private static func extract(_ archive: URL, into destination: URL) async throws {
        try await Task.detached(priority: .utility) {
            let summary = try run("/usr/bin/zipinfo", ["-t", archive.path])
            let words = summary.split { $0.isWhitespace || $0 == "," }
            guard words.count >= 5, let count = Int(words[0]), let size = Int(words[2]),
                words[3] == "bytes", words[4] == "uncompressed"
            else { throw FeedError.invalidBundle }
            guard (1...archiveEntryLimit).contains(count), (1...extractedLimit).contains(size)
            else { throw FeedError.tooLarge }
            // bsdtar's default path checks reject traversal and extraction through symlinks.
            _ = try run("/usr/bin/tar", [
                "-xf", archive.path, "-C", destination.path,
                "--no-same-owner", "--no-same-permissions", "--no-mac-metadata",
            ])
        }.value
    }

    private static func run(_ tool: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.environment = ["LC_ALL": "C"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = output
        try process.run()
        var diagnostics = Data()
        let reader = output.fileHandleForReading
        while let chunk = try reader.read(upToCount: 4_096), !chunk.isEmpty {
            diagnostics.append(contentsOf: chunk.prefix(max(0, 4_096 - diagnostics.count)))
        }
        process.waitUntilExit()
        let detail = String(decoding: diagnostics, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationReason == .exit, process.terminationStatus == 0
        else { throw FeedError.archiveToolFailed(detail) }
        return detail
    }

    private static func checkStagedApp(in directory: URL, release: FolderitRelease) throws -> URL {
        let files = FileManager.default
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey]
        let contents = try files.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
        guard contents.count == 1, let app = contents.first, app.lastPathComponent == "Folderit.app"
        else { throw FeedError.invalidBundle }
        let appValues = try app.resourceValues(forKeys: keys)
        guard appValues.isDirectory == true, appValues.isSymbolicLink == false else { throw FeedError.invalidBundle }
        var walkError: (any Error)?
        guard let tree = files.enumerator(at: app, includingPropertiesForKeys: Array(keys), errorHandler: { _, error in
            walkError = error
            return false
        }) else { throw FeedError.invalidBundle }
        for case let item as URL in tree {
            let values = try item.resourceValues(forKeys: keys)
            guard item.pathExtension.lowercased() != "app", values.isSymbolicLink == false,
                values.isDirectory == true || values.isRegularFile == true
            else { throw FeedError.invalidBundle }
        }
        if let walkError { throw walkError }
        let info = try readFile(app.appendingPathComponent("Contents/Info.plist"), limit: 64 * 1024)
        let metadata = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
        guard metadata?["CFBundleIdentifier"] as? String == ManagedAppBundleDescriptor.bundleIdentifier,
            metadata?["CFBundleShortVersionString"] as? String == release.version,
            (metadata?["CFBundleVersion"] as? String).flatMap(Int.init) == release.build,
            metadata?["CFBundleExecutable"] as? String == ManagedAppBundleDescriptor.executableName,
            files.isExecutableFile(atPath: app.appendingPathComponent("Contents/MacOS/FolderitApp").path)
        else { throw FeedError.invalidBundle }
        return app
    }
}

private enum FeedError: LocalizedError {
    case invalidSource
    case invalidManifest
    case invalidArchiveURL
    case tooLarge
    case http(Int)
    case checksumMismatch
    case invalidBundle
    case archiveToolFailed(String)
    case cleanup(String, String)

    var errorDescription: String? {
        switch self {
        case .invalidSource: FolderitLanguage.current.text("update.invalidSource")
        case .invalidManifest: FolderitLanguage.current.text("update.invalidManifest")
        case .invalidArchiveURL: FolderitLanguage.current.text("update.invalidArchiveURL")
        case .tooLarge: FolderitLanguage.current.text("update.tooLarge")
        case .http(let status): FolderitLanguage.current.text("update.http", status)
        case .checksumMismatch: FolderitLanguage.current.text("update.checksumMismatch")
        case .invalidBundle: FolderitLanguage.current.text("update.invalidBundle")
        case .archiveToolFailed(let detail): FolderitLanguage.current.text("update.archiveToolFailed", detail)
        case .cleanup(let error, let cleanupError): FolderitLanguage.current.text("update.cleanup", error, cleanupError)
        }
    }
}
