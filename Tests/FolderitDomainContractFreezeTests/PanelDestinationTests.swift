import FolderitDomain
import Foundation
import Testing

@testable import FolderitServices

struct PanelDestinationTests {
    private func dialog(_ kind: DialogKind) -> DialogContext {
        DialogContext(
            id: "fixture", ownerPID: 0, windowID: 0, frame: .zero,
            kind: kind, appBundleID: "fixture")
    }

    @Test func packageSearchHitsBehaveLikeDocuments() throws {
        let app = URL(fileURLWithPath: "/System/Applications/TextEdit.app", isDirectory: false)
        let intended = try PathTransferService.destination(for: app, in: dialog(.openPanel))
        // Standardizing a bundle URL can add a trailing slash on macOS.
        #expect(intended.selection?.path == app.path)
        #expect(intended.directory.path == "/System/Applications")
        #expect(try PathTransferService.destination(for: app, in: dialog(.savePanel)).selection == nil)
        #expect(throws: FolderitError.pathApplyFailed(.unsupportedDialog)) {
            try PathTransferService.destination(for: app, in: dialog(.chooseDirectory))
        }
        let openedInFinder = URL(fileURLWithPath: app.path, isDirectory: true)
        #expect(
            try PathTransferService.destination(for: openedInFinder, in: dialog(.openPanel)).directory == openedInFinder
        )
    }

    @Test func offscreenFileIsCenteredBeforeHitTesting() {
        // Geometry observed on the standalone open panel. The row was below
        // the viewport despite being present in the accessibility tree.
        #expect(
            PathTransferService.scrollFraction(
                current: 0, position: 605, viewportStart: 269,
                viewportLength: 292, contentLength: 350) == 1)
        #expect(
            PathTransferService.scrollFraction(
                current: 0.8, position: 30, viewportStart: 400,
                viewportLength: 300, contentLength: 900) == 0)
        #expect(
            PathTransferService.scrollFraction(
                current: 0.5, position: 200, viewportStart: 100,
                viewportLength: 200, contentLength: 600) == nil)
    }

    @Test func staleSpotlightHitShowsRecoverableReason() {
        let missing = URL(fileURLWithPath: "/Folderit-Missing-" + UUID().uuidString)
        #expect(throws: FolderitError.pathApplyFailed(.targetPathMissing)) {
            try PathTransferService.destination(for: missing, in: dialog(.openPanel))
        }
    }
}
