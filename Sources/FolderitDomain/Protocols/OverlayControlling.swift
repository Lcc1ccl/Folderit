import Foundation

@MainActor
public protocol OverlayControlling: Sendable {
    var isVisible: Bool { get }
    func show(dialog: DialogContext, items: [OverlayItem])
    func update(dialog: DialogContext, items: [OverlayItem])
    func hide()
}
