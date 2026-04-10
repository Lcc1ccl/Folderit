import CoreGraphics
import Foundation
import Testing
@testable import FolderSwingDomain
@testable import FolderSwingServices

struct FinderAutomationAndOverlayStubTests {
    @Test("AppleScript finder provider parses tab-separated lines into context items")
    func appleScriptProviderParsesLines() async throws {
        let executor = StubAppleScriptExecutor(
            result: """
            Workspace\t/Users/lcc/Workspace\tfinder-window-2
            Downloads\t/Users/lcc/Downloads\tfinder-window-1
            """
        )
        let provider = AppleScriptFinderContextProvider(executor: executor)

        let items = try await provider.fetchCurrentContext()

        #expect(items.count == 2)
        #expect(items[0].title == "Workspace")
        #expect(items[0].path == "/Users/lcc/Workspace")
        #expect(items[0].sourceWindowKey == "finder-window-2")
        #expect(items[1].title == "Downloads")
    }

    @Test("AppleScript finder provider ignores malformed or empty lines")
    func appleScriptProviderIgnoresMalformedLines() async throws {
        let executor = StubAppleScriptExecutor(
            result: """

            BadLineWithoutTabs
            Projects\t/Users/lcc/Projects
            \t\t
            """
        )
        let provider = AppleScriptFinderContextProvider(executor: executor)

        let items = try await provider.fetchCurrentContext()

        #expect(items.count == 1)
        #expect(items[0].title == "Projects")
        #expect(items[0].path == "/Users/lcc/Projects")
        #expect(items[0].sourceWindowKey == nil)
    }

    @MainActor
    @Test("No-op overlay controller tracks show update hide state")
    func noOpOverlayControllerTracksState() async {
        let controller = NoOpOverlayController()
        let dialog = DialogContext(
            id: "dialog-1",
            ownerPID: 10,
            windowID: 42,
            frame: CGRect(x: 0, y: 0, width: 800, height: 600),
            kind: .openPanel,
            appBundleID: "com.example.host"
        )
        let initialItems = [
            OverlayItem(id: "finder:/Users/lcc/Workspace", title: "Workspace", subtitle: "/Users/lcc", path: "/Users/lcc/Workspace", kind: .finderContext, isDefault: true),
        ]
        let updatedItems = [
            OverlayItem(id: "favorite:/Users/lcc/Projects", title: "Projects", subtitle: "/Users/lcc", path: "/Users/lcc/Projects", kind: .favorite, isDefault: false),
        ]

        controller.show(dialog: dialog, items: initialItems)
        var snapshot = controller.snapshot
        #expect(snapshot.isVisible)
        #expect(snapshot.dialog == dialog)
        #expect(snapshot.items == initialItems)

        controller.update(dialog: dialog, items: updatedItems)
        snapshot = controller.snapshot
        #expect(snapshot.items == updatedItems)

        controller.hide()
        snapshot = controller.snapshot
        #expect(!snapshot.isVisible)
        #expect(snapshot.dialog == nil)
        #expect(snapshot.items.isEmpty)
    }
}

private struct StubAppleScriptExecutor: AppleScriptExecuting {
    let result: String

    func execute(script: String) throws -> String {
        result
    }
}
