import CoreGraphics
import Foundation
import Testing
@testable import FolderitDomain
@testable import FolderitServices

struct FinderAutomationAndOverlayStubTests {
    @Test("Finder preserves front-to-back order and decodes file URLs")
    func appleScriptProviderParsesLines() async throws {
        let executor = StubAppleScriptExecutor(
            result: """
            finder-window-2\tfile:///Users/example/Workspace/
            finder-window-1\tfile:///Users/example/Down%09loads/
            """
        )
        let provider = AppleScriptFinderContextProvider(executor: executor)

        let items = try await provider.fetchCurrentContext()

        #expect(items.count == 2)
        #expect(items[0].title == "Workspace")
        #expect(items[0].path == "/Users/example/Workspace")
        #expect(items[0].sourceWindowKey == "finder-window-2")
        #expect(items[1].title == "Down\tloads")
    }

    @Test("AppleScript finder provider ignores malformed or empty lines")
    func appleScriptProviderIgnoresMalformedLines() async throws {
        let executor = StubAppleScriptExecutor(
            result: """

            BadLineWithoutTabs
            102\tfile:///Users/example/Projects
            \t\t
            """
        )
        let provider = AppleScriptFinderContextProvider(executor: executor)

        let items = try await provider.fetchCurrentContext()

        #expect(items.count == 1)
        #expect(items[0].title == "Projects")
        #expect(items[0].path == "/Users/example/Projects")
        #expect(items[0].sourceWindowKey == "102")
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
            OverlayItem(id: "finder:/Users/example/Workspace", title: "Workspace", subtitle: "/Users/example", path: "/Users/example/Workspace", kind: .finderContext, isDefault: true),
        ]
        let updatedItems = [
            OverlayItem(id: "favorite:/Users/example/Projects", title: "Projects", subtitle: "/Users/example", path: "/Users/example/Projects", kind: .favorite, isDefault: false),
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
