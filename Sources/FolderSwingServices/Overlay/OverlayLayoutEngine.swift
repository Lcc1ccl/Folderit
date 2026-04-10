import CoreGraphics
import Foundation

public enum OverlayLayoutEngine {
  private static let margin: CGFloat = 8

  public static func frame(for dialogFrame: CGRect, overlaySize: CGSize, visibleFrame: CGRect)
    -> CGRect
  {
    let availableBelow = dialogFrame.minY - visibleFrame.minY
    let placeBelow = availableBelow >= overlaySize.height + margin
    let leftAlignedX = dialogFrame.minX
    let rightAlignedX = dialogFrame.maxX - overlaySize.width

    var origin = CGPoint(
      x: leftAlignedX + overlaySize.width <= visibleFrame.maxX ? leftAlignedX : rightAlignedX,
      y: placeBelow
        ? dialogFrame.minY - overlaySize.height - margin
        : dialogFrame.maxY + margin
    )

    origin.x = min(origin.x, visibleFrame.maxX - overlaySize.width)
    origin.x = max(origin.x, visibleFrame.minX)

    let maxY = visibleFrame.maxY - overlaySize.height
    origin.y = min(origin.y, maxY)
    origin.y = max(origin.y, visibleFrame.minY)

    return CGRect(origin: origin, size: overlaySize)
  }
}
