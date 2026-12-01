import Foundation
import FolderitDomain

public struct OverlaySnapshot: Equatable, Sendable {
    public var isVisible: Bool
    public var dialog: DialogContext?
    public var items: [OverlayItem]

    public init(isVisible: Bool = false, dialog: DialogContext? = nil, items: [OverlayItem] = []) {
        self.isVisible = isVisible
        self.dialog = dialog
        self.items = items
    }
}

@MainActor
public final class NoOpOverlayController: OverlayControlling {
    public private(set) var snapshot = OverlaySnapshot()
    public var isVisible: Bool { snapshot.isVisible }

    public init() {}

    public func show(dialog: DialogContext, items: [OverlayItem]) {
        snapshot = OverlaySnapshot(isVisible: true, dialog: dialog, items: items)
    }

    public func update(dialog: DialogContext, items: [OverlayItem]) {
        snapshot = OverlaySnapshot(isVisible: true, dialog: dialog, items: items)
    }

    public func hide() {
        snapshot = OverlaySnapshot()
    }
}
