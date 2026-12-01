import Foundation
import Testing

@testable import FolderitApp
@testable import FolderitServices

struct DevelopmentBundleTests {
    @Test func bundledGuideAndSignatureSurviveInterruptedUpgrade() throws {
        let files = FileManager.default
        // Use the checkout's ignored build folder, never a user's installed copy.
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let root = project.appendingPathComponent(".build/DevelopmentBundleTests-" + UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let app = root.appendingPathComponent("Development.app")
        let fixture = root.appendingPathComponent("fixture")
        try Data("#!/bin/sh\nexit 0\n".utf8).write(to: fixture)
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fixture.path)
        try AppRuntimeIdentity.prepareDevelopmentBundle(at: app, executable: fixture, projectRoot: project)
        #expect(Bundle(url: app)?.bundleIdentifier == ManagedAppBundleDescriptor.developmentBundleIdentifier)
        let video = app.appendingPathComponent("Contents/Resources/Guide/FinderToPanel.mp4")
        #expect(
            try Data(contentsOf: video)
                == Data(contentsOf: project.appendingPathComponent("scripts/resources/Guide/FinderToPanel.mp4")))
        let signature = app.appendingPathComponent("Contents/_CodeSignature/CodeResources")
        let firstSignature = try Data(contentsOf: signature)
        #expect(throws: (any Error).self) {
            try AppRuntimeIdentity.prepareDevelopmentBundle(at: app, executable: fixture, projectRoot: root)
        }
        #expect(try Data(contentsOf: signature) == firstSignature)
        #expect(try files.contentsOfDirectory(atPath: root.path).sorted() == ["Development.app", "fixture"])
        #expect(
            try AppRuntimeIdentity.resourceRoot(
                executable: root.appendingPathComponent("FolderitApp"),
                directory: URL(fileURLWithPath: "/")
            ).path == project.path)
    }
}
