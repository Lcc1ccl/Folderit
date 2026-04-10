import AppKit
import ApplicationServices
import FolderSwingDomain
import Foundation

public protocol AXDialogInspecting: Sendable {
    func inspect(snapshot: WindowSnapshot, frontmostApp: FrontAppMonitor.FrontmostApp?) -> DialogContext?
}

public struct AXDialogInspector: AXDialogInspecting {
    public init() {}

    public func inspect(snapshot: WindowSnapshot, frontmostApp: FrontAppMonitor.FrontmostApp?) -> DialogContext? {
        guard snapshot.isOnScreen,
              snapshot.layer == 0,
              let frontmostApp,
              snapshot.ownerPID == frontmostApp.processID,
              snapshot.bounds.width >= 320,
              snapshot.bounds.height >= 180
        else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(snapshot.ownerPID)
        let focusedWindow = focusedWindowElement(for: appElement)
        let candidateWindow = matchingWindowElement(for: snapshot, appElement: appElement) ?? focusedWindow

        guard let windowElement = candidateWindow else {
            return nil
        }

        let role = stringValue(attribute: kAXRoleAttribute as CFString, element: windowElement)
        let subrole = stringValue(attribute: kAXSubroleAttribute as CFString, element: windowElement)
        let title = stringValue(attribute: kAXTitleAttribute as CFString, element: windowElement) ?? snapshot.title

        guard DialogWindowSemantics.looksLikeFileDialog(
            title: title,
            role: role,
            subrole: subrole
        ) else {
            return nil
        }

        let rawFrame = frameValue(for: windowElement) ?? snapshot.bounds
        let convertedAXFrame = ScreenCoordinateNormalizer.appKitFrame(fromTopLeftFrame: rawFrame)
        let frame = Self.preferredFrame(snapshotFrame: snapshot.bounds, axFrame: convertedAXFrame)
        let kind = DialogWindowSemantics.inferKind(title: title, role: role, subrole: subrole)

        return DialogContext(
            id: "\(snapshot.ownerPID)-\(snapshot.windowID)",
            ownerPID: snapshot.ownerPID,
            windowID: snapshot.windowID,
            frame: frame,
            kind: kind,
            appBundleID: frontmostApp.bundleIdentifier,
            createdAt: .now,
            title: title
        )
    }

    public static func preferredFrame(snapshotFrame: CGRect, axFrame: CGRect?) -> CGRect {
        guard let axFrame else {
            return snapshotFrame
        }

        let areaDelta = abs((axFrame.width * axFrame.height) - (snapshotFrame.width * snapshotFrame.height))
        let originDelta = abs(axFrame.minX - snapshotFrame.minX) + abs(axFrame.minY - snapshotFrame.minY)

        if areaDelta > max(24_000, snapshotFrame.width * snapshotFrame.height * 0.35) || originDelta > 160 {
            return snapshotFrame
        }

        return axFrame
    }

    private func matchingWindowElement(for snapshot: WindowSnapshot, appElement: AXUIElement) -> AXUIElement? {
        let matches: [WindowMatch] = windows(for: appElement)
            .compactMap { element in
                let role = stringValue(attribute: kAXRoleAttribute as CFString, element: element)
                let subrole = stringValue(attribute: kAXSubroleAttribute as CFString, element: element)
                let title = stringValue(attribute: kAXTitleAttribute as CFString, element: element)
                guard let frame = frameValue(for: element) else {
                    return nil
                }

                let score = DialogWindowSemantics.matchScore(
                    snapshotTitle: snapshot.title,
                    snapshotBounds: snapshot.bounds,
                    role: role,
                    subrole: subrole,
                    title: title,
                    frame: frame
                )
                guard score > 0 else { return nil }

                return WindowMatch(element: element, score: score)
            }
        return matches.sorted(by: { lhs, rhs in lhs.score > rhs.score }).first?.element
    }

    private func focusedWindowElement(for appElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value)
        guard status == .success, let value else {
            return nil
        }

        return (value as! AXUIElement)
    }

    private func windows(for appElement: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)
        guard status == .success, let value, let windows = value as? [AXUIElement] else {
            return []
        }
        return windows
    }

    private func stringValue(attribute: CFString, element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success else {
            return nil
        }
        return value as? String
    }

    private func frameValue(for element: AXUIElement) -> CGRect? {
        guard let position = pointValue(attribute: kAXPositionAttribute as CFString, element: element),
              let size = sizeValue(attribute: kAXSizeAttribute as CFString, element: element)
        else {
            return nil
        }

        return CGRect(origin: CGPoint(x: position.x, y: position.y), size: CGSize(width: size.width, height: size.height))
    }

    private func pointValue(attribute: CFString, element: AXUIElement) -> CGPoint? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success,
              let axValue = value,
              CFGetTypeID(axValue) == AXValueGetTypeID()
        else {
            return nil
        }

        var point = CGPoint.zero
        guard AXValueGetValue((axValue as! AXValue), .cgPoint, &point) else {
            return nil
        }
        return point
    }

    private func sizeValue(attribute: CFString, element: AXUIElement) -> CGSize? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success,
              let axValue = value,
              CFGetTypeID(axValue) == AXValueGetTypeID()
        else {
            return nil
        }

        var size = CGSize.zero
        guard AXValueGetValue((axValue as! AXValue), .cgSize, &size) else {
            return nil
        }
        return size
    }
}

private struct WindowMatch {
    let element: AXUIElement
    let score: Int
}

public enum DialogWindowSemantics {
    public static func looksLikeFileDialog(title: String?, role: String?, subrole: String?) -> Bool {
        let normalizedRole = normalized(role)
        let normalizedSubrole = normalized(subrole)

        if normalizedRole.contains("sheet") || normalizedSubrole.contains("sheet") {
            return true
        }

        if normalizedSubrole.contains("dialog") {
            return true
        }

        return inferKind(title: title, role: role, subrole: subrole) != .unknown
    }

    public static func inferKind(title: String?, role: String?, subrole: String?) -> DialogKind {
        let normalizedTitle = normalized(title)
        let normalizedRole = normalized(role)
        let normalizedSubrole = normalized(subrole)

        if normalizedTitle.contains("save") {
            return .savePanel
        }

        if normalizedTitle.contains("choose") || normalizedTitle.contains("folder") || normalizedTitle.contains("directory") {
            return .chooseDirectory
        }

        if normalizedTitle.contains("open")
            || normalizedRole.contains("sheet")
            || normalizedSubrole.contains("sheet")
            || normalizedSubrole.contains("dialog")
        {
            return .openPanel
        }

        return .unknown
    }

    public static func matchScore(
        snapshotTitle: String?,
        snapshotBounds: CGRect,
        role: String?,
        subrole: String?,
        title: String?,
        frame: CGRect
    ) -> Int {
        guard looksLikeFileDialog(title: title ?? snapshotTitle, role: role, subrole: subrole) else {
            return 0
        }

        var score = 0
        let frameDelta = abs(frame.minX - snapshotBounds.minX)
            + abs(frame.minY - snapshotBounds.minY)
            + abs(frame.width - snapshotBounds.width)
            + abs(frame.height - snapshotBounds.height)

        if frameDelta <= 6 {
            score += 4
        } else if frameDelta <= 40 {
            score += 2
        }

        if let title, let snapshotTitle, normalized(title) == normalized(snapshotTitle) {
            score += 1
        }

        if normalized(role).contains("sheet") || normalized(subrole).contains("dialog") || normalized(subrole).contains("sheet") {
            score += 1
        }

        return score
    }

    private static func normalized(_ value: String?) -> String {
        (value ?? "").lowercased()
    }
}

public enum ScreenCoordinateNormalizer {
    public static func appKitFrame(fromTopLeftFrame rawFrame: CGRect) -> CGRect {
        guard let descriptor = ScreenDescriptor.matching(rawFrame: rawFrame) else {
            return rawFrame
        }

        let xOffset = rawFrame.minX - descriptor.rawFrame.minX
        let yOffset = rawFrame.minY - descriptor.rawFrame.minY

        return CGRect(
            x: descriptor.appKitFrame.minX + xOffset,
            y: descriptor.appKitFrame.maxY - yOffset - rawFrame.height,
            width: rawFrame.width,
            height: rawFrame.height
        )
    }
}

private struct ScreenDescriptor {
    let rawFrame: CGRect
    let appKitFrame: CGRect

    static func matching(rawFrame: CGRect) -> ScreenDescriptor? {
        all.first(where: { descriptor in
            descriptor.rawFrame.intersects(rawFrame)
                || descriptor.rawFrame.contains(CGPoint(x: rawFrame.midX, y: rawFrame.midY))
        })
    }

    private static var all: [ScreenDescriptor] {
        NSScreen.screens.compactMap { screen in
            guard let displayNumber = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }

            let displayID = CGDirectDisplayID(displayNumber.uint32Value)
            return ScreenDescriptor(
                rawFrame: CGDisplayBounds(displayID),
                appKitFrame: screen.frame
            )
        }
    }
}
