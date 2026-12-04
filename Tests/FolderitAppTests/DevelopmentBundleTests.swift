import Foundation
import Testing

@testable import FolderitApp
@testable import FolderitServices

struct DevelopmentBundleTests {
    @Test func bundledResourcesAndSignatureSurviveInterruptedUpgrade() throws {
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
        let bundle = try #require(Bundle(url: app))
        #expect(bundle.bundleIdentifier == ManagedAppBundleDescriptor.developmentBundleIdentifier)
        let languages = ["en", "zh-Hans", "ko", "ja", "es", "pt"]
        #expect(Set(bundle.localizations) == Set(languages))
        for language in languages {
            for table in ["Localizable.strings", "InfoPlist.strings"] {
                let path = "\(language).lproj/\(table)"
                let bundled = app.appendingPathComponent("Contents/Resources/\(path)")
                let source = project.appendingPathComponent("Sources/FolderitDomain/Resources/\(path)")
                #expect(try Data(contentsOf: bundled) == Data(contentsOf: source))
            }
        }
        let guide = "Contents/Resources/Guide/"
        for clip in GuideClip.allCases {
            let files = [clip.movieName + ".mp4", clip.posterName(.third, completed: true) + ".png"] +
                GuideStage.allCases.map { clip.posterName($0, completed: false) + ".png" }
            for file in files {
                #expect(
                    try Data(contentsOf: app.appendingPathComponent(guide + file))
                        == Data(contentsOf: project.appendingPathComponent("scripts/resources/Guide/" + file)))
            }
        }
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
