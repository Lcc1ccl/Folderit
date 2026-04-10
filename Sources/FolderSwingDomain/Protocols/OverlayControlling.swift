import Foundation

@MainActor
public protocol OverlayControlling: Sendable {
    func show(dialog: DialogContext, items: [OverlayItem])
    func update(dialog: DialogContext, items: [OverlayItem])
    func hide()
}
