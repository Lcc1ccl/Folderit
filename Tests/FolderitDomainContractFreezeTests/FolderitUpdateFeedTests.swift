import CryptoKit
import Foundation
import Testing

@testable import FolderitServices

struct FolderitUpdateFeedTests {
    @Test("A local feed offers only a newer build")
    func selectsOnlyNewerBuilds() async throws {
        let fixture = try Fixture()
        defer { try? fixture.remove() }
        #expect(try await fixture.feed.check(installedBuild: 3) == nil)

        let release = Fixture.release(build: 4)
        try fixture.writeManifest(release)

        #expect(try await fixture.feed.check(installedBuild: 3) == release)
        #expect(try await fixture.feed.check(installedBuild: 4) == nil)
        #expect(try await fixture.feed.check(installedBuild: 5) == nil)
    }

    @Test("A local manifest rejects archive names that point to another source")
    func rejectsInvalidArchiveSource() async throws {
        let fixture = try Fixture()
        defer { try? fixture.remove() }
        try fixture.writeManifest(Fixture.release(build: 4, archive: "https://example.invalid/Folderit.zip"))

        await #expect(throws: (any Error).self) {
            _ = try await fixture.feed.check(installedBuild: 3)
        }
    }

    @Test("A verified archive stages a single app with the expected build")
    func stagesVerifiedArchive() async throws {
        let fixture = try Fixture()
        defer { try? fixture.remove() }
        let release = try fixture.makeArchive(build: 4)
        try fixture.writeManifest(release)

        let app = try await fixture.feed.stage(release, under: fixture.downloads)

        #expect(app.lastPathComponent == "Folderit.app")
        #expect(app.deletingLastPathComponent().lastPathComponent.hasPrefix("download-"))
        let stagedFiles = try FileManager.default.contentsOfDirectory(atPath: app.deletingLastPathComponent().path)
        #expect(stagedFiles == ["Folderit.app"])
    }

    @Test("A checksum mismatch is rejected before an archive is staged")
    func rejectsChecksumMismatch() async throws {
        let fixture = try Fixture()
        defer { try? fixture.remove() }
        _ = try fixture.makeArchive(build: 4)

        await #expect(throws: (any Error).self) {
            _ = try await fixture.feed.stage(Fixture.release(build: 4), under: fixture.downloads)
        }

        #expect(!FileManager.default.fileExists(atPath: fixture.downloads.path))
    }

    @Test("A mismatched app build is rejected after extraction and staging is cleared")
    func cleansUpMismatchedBuild() async throws {
        let fixture = try Fixture()
        defer { try? fixture.remove() }
        let actual = try fixture.makeArchive(build: 4)
        let release = Fixture.release(build: 5, sha256: actual.sha256)

        await #expect(throws: (any Error).self) {
            _ = try await fixture.feed.stage(release, under: fixture.downloads)
        }

        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.downloads.path).isEmpty)
    }

    private struct Fixture {
        let root: URL
        var manifest: URL { root.appendingPathComponent("release.json") }
        var downloads: URL { root.appendingPathComponent("updates", isDirectory: true) }
        var feed: FolderitUpdateFeed { FolderitUpdateFeed(manifestURL: manifest) }

        init() throws {
            let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            root = repository.appendingPathComponent(".build/folderit-feed-fixtures/\(UUID())", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }

        func remove() throws { try FileManager.default.removeItem(at: root) }

        static func release(build: Int, archive: String = "Folderit-current.zip",
            sha256: String = String(repeating: "0", count: 64)
        ) -> FolderitRelease {
            FolderitRelease(version: "0.3.1", build: build, archive: archive, sha256: sha256)
        }

        func writeManifest(_ release: FolderitRelease) throws {
            try JSONEncoder().encode(release).write(to: manifest)
        }

        func makeArchive(build: Int) throws -> FolderitRelease {
            let files = FileManager.default
            let release = Self.release(build: build)
            let app = root.appendingPathComponent("Folderit.app", isDirectory: true)
            let binaryDirectory = app.appendingPathComponent("Contents/MacOS", isDirectory: true)
            try files.createDirectory(at: binaryDirectory, withIntermediateDirectories: true)
            let binary = binaryDirectory.appendingPathComponent(ManagedAppBundleDescriptor.executableName)
            try Data("feed fixture".utf8).write(to: binary)
            try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)

            var metadata = ManagedAppBundleDescriptor.infoPlist()
            metadata["CFBundleShortVersionString"] = release.version
            metadata["CFBundleVersion"] = String(build)
            let plist = try PropertyListSerialization.data(fromPropertyList: metadata, format: .xml, options: 0)
            try plist.write(to: app.appendingPathComponent("Contents/Info.plist"))

            let archive = root.appendingPathComponent(release.archive)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-c", "-k", "--keepParent", app.path, archive.path]
            try process.run()
            process.waitUntilExit()
            try #require(process.terminationStatus == 0)
            let digest = try SHA256.hash(data: Data(contentsOf: archive)).map { String(format: "%02x", $0) }.joined()
            return Self.release(build: build, sha256: digest)
        }
    }
}
