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
        guard let focusedWindow = focusedWindowElement(for: appElement) else {
            return nil
        }

        let role = stringValue(attribute: kAXRoleAttribute as CFString, element: focusedWindow)
        let subrole = stringValue(attribute: kAXSubroleAttribute as CFString, element: focusedWindow)
        let title = stringValue(attribute: kAXTitleAttribute as CFString, element: focusedWindow) ?? snapshot.title
        let frame = Self.preferredFrame(snapshotFrame: snapshot.bounds, axFrame: frameValue(for: focusedWindow))
        let kind = inferKind(title: title, role: role, subrole: subrole)

        guard role == kAXWindowRole as String || subrole == kAXDialogSubrole as String || kind != .unknown else {
            return nil
        }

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

    static func preferredFrame(snapshotFrame: CGRect, axFrame: CGRect?) -> CGRect {
        guard let axFrame else {
            return snapshotFrame
        }

        let originDelta = hypot(snapshotFrame.minX - axFrame.minX, snapshotFrame.minY - axFrame.minY)
        let widthDelta = abs(snapshotFrame.width - axFrame.width)
        let heightDelta = abs(snapshotFrame.height - axFrame.height)

        let divergesMeaningfully =
            originDelta > 24
            || widthDelta > max(32, snapshotFrame.width * 0.15)
            || heightDelta > max(32, snapshotFrame.height * 0.15)

        return divergesMeaningfully ? snapshotFrame : axFrame
    }

    private func focusedWindowElement(for appElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value)
        guard status == .success, let value else {
            return nil
        }

        return (value as! AXUIElement)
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

    private func inferKind(title: String?, role: String?, subrole: String?) -> DialogKind {
        let normalizedTitle = (title ?? "").lowercased()
        let normalizedRole = (role ?? "").lowercased()
        let normalizedSubrole = (subrole ?? "").lowercased()

        if normalizedTitle.contains("save") {
            return .savePanel
        }

        if normalizedTitle.contains("open") || normalizedSubrole.contains("dialog") || normalizedRole.contains("sheet") {
            return .openPanel
        }

        if normalizedTitle.contains("choose") || normalizedTitle.contains("folder") || normalizedTitle.contains("directory") {
            return .chooseDirectory
        }

        return .unknown
    }
}
