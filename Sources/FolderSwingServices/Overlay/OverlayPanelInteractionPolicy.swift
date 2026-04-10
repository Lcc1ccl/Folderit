import Foundation

public struct OverlayPanelInteractionPolicy: Equatable, Sendable {
  public static let `default` = Self(
    ordersFrontRegardless: true,
    acceptsFirstMouse: true,
    canBecomeKey: false,
    canBecomeMain: false
  )

  public let ordersFrontRegardless: Bool
  public let acceptsFirstMouse: Bool
  public let canBecomeKey: Bool
  public let canBecomeMain: Bool

  public init(
    ordersFrontRegardless: Bool,
    acceptsFirstMouse: Bool,
    canBecomeKey: Bool,
    canBecomeMain: Bool
  ) {
    self.ordersFrontRegardless = ordersFrontRegardless
    self.acceptsFirstMouse = acceptsFirstMouse
    self.canBecomeKey = canBecomeKey
    self.canBecomeMain = canBecomeMain
  }
}
