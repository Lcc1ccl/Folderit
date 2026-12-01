import CoreGraphics
import Foundation
import Testing
@testable import FolderitDomain
@testable import FolderitServices

@MainActor
struct OverlaySessionControllerTests {
    @Test("Eligible dialog shows overlay, records recommendation count, and advances flow to shown")
    func eligibleDialogShowsOverlay() async {
        let overlay = RecordingOverlayController()
        let items = [
            OverlayItem(id: "finder:/Users/example/Workspace", title: "Workspace", subtitle: "/Users/example", path: "/Users/example/Workspace", kind: .finderContext, isDefault: true),
        ]
        let finderArgs = BoolRecorder()
        let counts = IntRecorder()
        let controller = OverlaySessionController(
            overlayController: overlay,
            loadRecommendedItems: { dialog, includeFinderContext in
                #expect(dialog.id == "dialog-1")
                await finderArgs.record(includeFinderContext)
                return items
            },
            onRecommendationCountChanged: { count in
                counts.record(count)
            }
        )

        let state = await controller.handle(dialog: makeDialog(id: "dialog-1"), permissionState: .allGranted)

        #expect(state.stage == .shown)
        #expect(await finderArgs.values == [true])
        #expect(counts.values == [1])
        #expect(overlay.events == [.show])
        #expect(overlay.snapshot.isVisible)
        #expect(overlay.snapshot.items == items)
    }

    @Test("Second eligible dialog updates visible overlay and keeps flow in shown")
    func secondEligibleDialogUpdatesOverlay() async {
        let overlay = RecordingOverlayController()
        let firstItems = [
            OverlayItem(id: "finder:/Users/example/Workspace", title: "Workspace", subtitle: "/Users/example", path: "/Users/example/Workspace", kind: .finderContext, isDefault: true),
        ]
        let secondItems = [
            OverlayItem(id: "favorite:/Users/example/Projects", title: "Projects", subtitle: "/Users/example", path: "/Users/example/Projects", kind: .favorite, isDefault: false),
        ]
        let sequence = OverlayItemSequence(values: [firstItems, secondItems])
        let controller = OverlaySessionController(
            overlayController: overlay,
            loadRecommendedItems: { _, _ in
                await sequence.next()
            },
            onRecommendationCountChanged: { _ in }
        )

        _ = await controller.handle(dialog: makeDialog(id: "dialog-1"), permissionState: .allGranted)
        let state = await controller.handle(dialog: makeDialog(id: "dialog-2"), permissionState: .allGranted)

        #expect(state.stage == .shown)
        #expect(overlay.events == [.show, .update])
        #expect(overlay.snapshot.dialog?.id == "dialog-2")
        #expect(overlay.snapshot.items == secondItems)
    }

    @Test("Nil dialog hides overlay and clears recommendation count")
    func nilDialogHidesOverlay() async {
        let overlay = RecordingOverlayController()
        let counts = IntRecorder()
        let controller = OverlaySessionController(
            overlayController: overlay,
            loadRecommendedItems: { _, _ in
                [OverlayItem(id: "recent:/tmp", title: "Temp", subtitle: "/tmp", path: "/tmp", kind: .recent, isDefault: false)]
            },
            onRecommendationCountChanged: { count in
                counts.record(count)
            }
        )

        _ = await controller.handle(dialog: makeDialog(id: "dialog-1"), permissionState: .allGranted)
        let state = await controller.handle(dialog: nil, permissionState: .allGranted)

        #expect(state.stage == .dismissed)
        #expect(counts.values == [1, 0])
        #expect(overlay.events == [.show, .hide])
        #expect(!overlay.snapshot.isVisible)
        #expect(overlay.snapshot.dialog == nil)
    }

}

@MainActor
private final class RecordingOverlayController: OverlayControlling {
    enum Event: Equatable {
        case show
        case update
        case hide
    }

    private(set) var events: [Event] = []
    private(set) var snapshot = OverlaySnapshot()
    var isVisible: Bool { snapshot.isVisible }

    func show(dialog: DialogContext, items: [OverlayItem]) {
        events.append(.show)
        snapshot = OverlaySnapshot(isVisible: true, dialog: dialog, items: items)
    }

    func update(dialog: DialogContext, items: [OverlayItem]) {
        events.append(.update)
        snapshot = OverlaySnapshot(isVisible: true, dialog: dialog, items: items)
    }

    func hide() {
        events.append(.hide)
        snapshot = OverlaySnapshot()
    }
}

private func makeDialog(id: String) -> DialogContext {
    DialogContext(
        id: id,
        ownerPID: 10,
        windowID: 42,
        frame: CGRect(x: 0, y: 0, width: 800, height: 600),
        kind: .openPanel,
        appBundleID: "com.google.Chrome"
    )
}


actor BoolRecorder {
    private(set) var values: [Bool] = []

    func record(_ value: Bool) {
        values.append(value)
    }
}

@MainActor
final class IntRecorder {
    private(set) var values: [Int] = []

    func record(_ value: Int) {
        values.append(value)
    }
}

actor OverlayItemSequence {
    private var values: [[OverlayItem]]

    init(values: [[OverlayItem]]) {
        self.values = values
    }

    func next() -> [OverlayItem] {
        guard !values.isEmpty else { return [] }
        return values.removeFirst()
    }
}
