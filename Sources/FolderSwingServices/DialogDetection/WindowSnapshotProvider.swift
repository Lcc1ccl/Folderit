import AppKit
import CoreGraphics
import Foundation

public struct WindowSnapshot: Equatable, Sendable {
    public let windowID: CGWindowID
    public let ownerPID: pid_t
    public let title: String?
    public let bounds: CGRect
    public let layer: Int
    public let isOnScreen: Bool

    public init(windowID: CGWindowID, ownerPID: pid_t, title: String?, bounds: CGRect, layer: Int, isOnScreen: Bool) {
        self.windowID = windowID
        self.ownerPID = ownerPID
        self.title = title
        self.bounds = bounds
        self.layer = layer
        self.isOnScreen = isOnScreen
    }
}

public protocol WindowSnapshotProviding: Sendable {
    func snapshots(frontmostPID: pid_t?) -> [WindowSnapshot]
}

public struct SystemWindowSnapshotProvider: WindowSnapshotProviding {
    public init() {}

    public func snapshots(frontmostPID: pid_t?) -> [WindowSnapshot] {
        guard let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        let desktopFrame = Self.desktopFrame()

        return infoList.compactMap { entry in
            guard let ownerPID = entry[kCGWindowOwnerPID as String] as? NSNumber,
                  frontmostPID == nil || ownerPID.int32Value == frontmostPID,
                  let windowID = entry[kCGWindowNumber as String] as? NSNumber,
                  let boundsDictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                  let quartzBounds = CGRect(dictionaryRepresentation: boundsDictionary)
            else {
                return nil
            }

            let layer = (entry[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
            let title = entry[kCGWindowName as String] as? String
            let isOnScreen = (entry[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? true
            let bounds = Self.appKitBounds(fromQuartzBounds: quartzBounds, desktopFrame: desktopFrame)

            return WindowSnapshot(
                windowID: CGWindowID(windowID.uint32Value),
                ownerPID: ownerPID.int32Value,
                title: title,
                bounds: bounds,
                layer: layer,
                isOnScreen: isOnScreen
            )
        }
    }

    static func appKitBounds(fromQuartzBounds bounds: CGRect, desktopFrame: CGRect) -> CGRect {
        guard !desktopFrame.isNull else {
            return bounds
        }

        return CGRect(
            x: bounds.origin.x,
            y: desktopFrame.maxY - bounds.origin.y - bounds.height,
            width: bounds.width,
            height: bounds.height
        )
    }

    private static func desktopFrame() -> CGRect {
        NSScreen.screens.reduce(into: CGRect.null) { partialResult, screen in
            partialResult = partialResult.union(screen.frame)
        }
    }
}
