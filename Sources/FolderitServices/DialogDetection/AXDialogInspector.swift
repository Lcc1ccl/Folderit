import AppKit
import ApplicationServices
import FolderitDomain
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

        guard let panel = StandardFilePanel.focused(pid: snapshot.ownerPID),
              let rawFrame = AX.frame(panel.root)
        else { return nil }
        let frame = ScreenCoordinateNormalizer.appKitFrame(fromTopLeftFrame: rawFrame)
        let parentFrame = AX.frame(panel.window).map(ScreenCoordinateNormalizer.appKitFrame)
        let bounds = snapshot.bounds
        func matchesSnapshot(_ candidate: CGRect) -> Bool {
            let xDelta = abs(candidate.minX - bounds.minX)
            let yDelta = abs(candidate.minY - bounds.minY)
            let widthDelta = abs(candidate.width - bounds.width)
            let heightDelta = abs(candidate.height - bounds.height)
            return xDelta < 5 && yDelta < 5 && widthDelta < 5 && heightDelta < 5
        }
        guard matchesSnapshot(frame) || parentFrame.map(matchesSnapshot) == true else { return nil }
        return DialogContext(
            id: panel.id, ownerPID: snapshot.ownerPID, windowID: snapshot.windowID,
            frame: frame, kind: panel.kind, appBundleID: frontmostApp.bundleIdentifier,
            title: AX.string(panel.root, "AXDescription"),
            accessibilityRole: AX.string(panel.root, "AXRole"),
            accessibilitySubrole: AX.string(panel.root, "AXSubrole"),
            allowedFileExtensions: panel.allowedFileExtensions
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

}

public enum DialogWindowSemantics {
    public static func looksLikeFileDialog(title: String?, role: String?, subrole: String?, buttonTitles: [String] = []) -> Bool {
        guard hasDialogContainerSemantics(role: role, subrole: subrole) else {
            return false
        }

        guard hasFileDialogActionButton(buttonTitles) else {
            return false
        }

        return inferKind(title: title, role: role, subrole: subrole, buttonTitles: buttonTitles) != .unknown
    }

    public static func inferKind(title: String?, role: String?, subrole: String?, buttonTitles: [String] = []) -> DialogKind {
        let normalizedTitle = normalized(title)
        let normalizedButtons = buttonTitles.map(normalized)

        if normalizedButtons.contains(where: isSaveAction) {
            return .savePanel
        }

        if normalizedButtons.contains(where: isChooseAction) {
            return .chooseDirectory
        }

        if normalizedButtons.contains(where: isOpenAction) {
            return .openPanel
        }

        if normalizedTitle.contains("save") {
            return .savePanel
        }

        if normalizedTitle.contains("choose") || normalizedTitle.contains("folder") || normalizedTitle.contains("directory") {
            return .chooseDirectory
        }

        if normalizedTitle.contains("open")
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
        buttonTitles: [String] = [],
        frame: CGRect
    ) -> Int {
        guard looksLikeFileDialog(title: title ?? snapshotTitle, role: role, subrole: subrole, buttonTitles: buttonTitles) else {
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

    private static func hasFileDialogActionButton(_ buttonTitles: [String]) -> Bool {
        let normalizedButtons = buttonTitles.map(normalized)
        return normalizedButtons.contains(where: { isSaveAction($0) || isChooseAction($0) || isOpenAction($0) })
    }

    private static func hasDialogContainerSemantics(role: String?, subrole: String?) -> Bool {
        let normalizedRole = normalized(role)
        let normalizedSubrole = normalized(subrole)
        return normalizedRole.contains("sheet")
            || normalizedSubrole.contains("sheet")
            || normalizedSubrole.contains("dialog")
    }

    private static func isSaveAction(_ value: String) -> Bool {
        value == "save" || value == "保存"
    }

    private static func isChooseAction(_ value: String) -> Bool {
        // AppKit's Common table uses these exact labels for the Choose action.
        switch value {
        case "choose", "choose folder", "选择", "选取", "선택", "選択", "seleccionar", "escolher": true
        default: false
        }
    }

    private static func isOpenAction(_ value: String) -> Bool {
        value == "open" || value == "打开"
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
