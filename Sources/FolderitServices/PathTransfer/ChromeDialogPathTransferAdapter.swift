import ApplicationServices
import AppKit
import Foundation
import FolderitDomain

struct ChromeDialogPathTransferAdapter: Sendable {
    private let eventSender: any PathTransferEventSending
    private let sleeper: any PathTransferSleeping
    private let logger = Log()

    init(
        eventSender: any PathTransferEventSending,
        sleeper: any PathTransferSleeping
    ) {
        self.eventSender = eventSender
        self.sleeper = sleeper
    }

    func supports(dialog: DialogContext) -> Bool {
        dialog.appBundleID == "com.google.Chrome"
            && (dialog.kind == .savePanel || dialog.kind == .chooseDirectory)
    }

    func applyDirectory(_ url: URL, to dialog: DialogContext) async throws -> Bool {
        guard supports(dialog: dialog) else {
            return false
        }

        await logger.record(.info, "chrome_path_transfer_start", metadata: [
            "dialogID": dialog.id,
            "kind": dialog.kind.rawValue,
            "targetPath": url.path,
        ])
        activateApplicationIfPossible(bundleIdentifier: dialog.appBundleID)

        if try await openVisibleRow(named: url.lastPathComponent, in: dialog) {
            await logger.record(.info, "chrome_path_transfer_row_open_verified", metadata: [
                "dialogID": dialog.id,
                "kind": dialog.kind.rawValue,
                "targetPath": url.path,
            ])
            return true
        }
        await logger.record(.info, "chrome_path_transfer_row_open_missed", metadata: [
            "dialogID": dialog.id,
            "kind": dialog.kind.rawValue,
            "targetPath": url.path,
        ])

        try validateBundleIdentifierForAppleScript(dialog.appBundleID)
        try invokeSystemEvents("""
        tell application id "\(dialog.appBundleID)" to activate
        delay 0.2
        tell application "System Events" to keystroke "G" using {command down, shift down}
        """)

        guard let field = await waitForGoToFolderField(dialog: dialog) else {
            await logger.record(.warning, "chrome_path_transfer_gofolder_field_missing", metadata: [
                "dialogID": dialog.id,
                "kind": dialog.kind.rawValue,
                "targetPath": url.path,
            ])
            return false
        }

        let status = AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, url.path as CFTypeRef)
        guard status == .success else {
            await logger.record(.warning, "chrome_path_transfer_gofolder_field_set_failed", metadata: [
                "dialogID": dialog.id,
                "kind": dialog.kind.rawValue,
                "targetPath": url.path,
                "status": "\(status.rawValue)",
            ])
            return false
        }

        _ = AXUIElementPerformAction(field, "AXConfirm" as CFString)
        await sleeper.sleep()

        do {
            try validateBundleIdentifierForAppleScript(dialog.appBundleID)
            try invokeSystemEvents("""
            tell application id "\(dialog.appBundleID)" to activate
            delay 0.2
            tell application "System Events"
                key code 36
                delay 0.2
                key code 36
            end tell
            """)
        } catch {
            try await eventSender.sendKey(keyCode: 36, to: dialog.ownerPID)
            await sleeper.sleep()
            try await eventSender.sendKey(keyCode: 36, to: dialog.ownerPID)
        }

        return true
    }

    private func waitForGoToFolderField(dialog: DialogContext, attempts: Int = 8) async -> AXUIElement? {
        for _ in 0..<attempts {
            if let field = goToFolderField(for: dialog) {
                return field
            }
            await sleeper.sleep()
        }

        return nil
    }

    private func goToFolderField(for dialog: DialogContext) -> AXUIElement? {
        for root in dialogRoots(for: dialog) {
            let elements = allDescendants(of: root)
            let hasCloseButton = elements.contains { element in
                stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXButtonRole as String
                    && (
                        stringValue(attribute: kAXDescriptionAttribute as CFString, element: element) == "关闭"
                        || stringValue(attribute: kAXTitleAttribute as CFString, element: element) == "关闭"
                    )
            }

            guard hasCloseButton else { continue }

            if let field = elements.first(where: { element in
                stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXTextFieldRole as String
                    && (stringValue(attribute: kAXValueAttribute as CFString, element: element) ?? "").isEmpty
            }) {
                return field
            }
        }

        return nil
    }

    private func openVisibleRow(named itemName: String, in dialog: DialogContext) async throws -> Bool {
        guard let row = await waitForVisibleRow(named: itemName, in: dialog) else {
            await logger.record(.info, "chrome_path_transfer_row_not_found", metadata: [
                "dialogID": dialog.id,
                "kind": dialog.kind.rawValue,
                "itemName": itemName,
            ])
            return false
        }

        if dialog.kind == .savePanel, let rowFrame = frame(of: row) {
            doubleClick(point: CGPoint(x: rowFrame.midX, y: rowFrame.midY))
        } else {
            _ = AXUIElementPerformAction(row, "AXOpen" as CFString)
        }
        for _ in 0..<8 {
            await sleeper.sleep()
            if let current = currentLocationName(for: dialog),
               current.localizedStandardCompare(itemName) == .orderedSame
            {
                await logger.record(.info, "chrome_path_transfer_row_open_location_match", metadata: [
                    "dialogID": dialog.id,
                    "kind": dialog.kind.rawValue,
                    "itemName": itemName,
                    "observedValue": current,
                ])
                return true
            }
        }
        await logger.record(.info, "chrome_path_transfer_row_open_no_match", metadata: [
            "dialogID": dialog.id,
            "kind": dialog.kind.rawValue,
            "itemName": itemName,
            "observedValue": currentLocationName(for: dialog) ?? "",
        ])
        return false
    }

    private func waitForVisibleRow(named itemName: String, in dialog: DialogContext, attempts: Int = 8) async -> AXUIElement? {
        for _ in 0..<attempts {
            if let row = visibleRow(named: itemName, in: dialog) {
                return row
            }
            await sleeper.sleep()
        }

        return nil
    }

    private func visibleRow(named itemName: String, in dialog: DialogContext) -> AXUIElement? {
        for root in dialogRoots(for: dialog) {
            let elements = allDescendants(of: root)
            if let row = elements.first(where: { element in
                stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXTextFieldRole as String
                    && stringValue(attribute: kAXValueAttribute as CFString, element: element) == itemName
                    && actionNames(of: element).contains("AXOpen")
            }) {
                return row
            }
        }

        return nil
    }

    private func currentLocationName(for dialog: DialogContext) -> String? {
        for root in dialogRoots(for: dialog) {
            let elements = allDescendants(of: root)
            for element in elements {
                if stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXPopUpButtonRole as String,
                   stringValue(attribute: kAXTitleAttribute as CFString, element: element) == "位置：",
                   let value = stringValue(attribute: kAXValueAttribute as CFString, element: element),
                   !value.isEmpty
                {
                    return value
                }
            }
        }

        return nil
    }

    private func dialogRoots(for dialog: DialogContext) -> [AXUIElement] {
        let appElement = AXUIElementCreateApplication(dialog.ownerPID)
        let windows = self.windows(for: appElement)
        var roots: [AXUIElement] = []

        for window in windows {
            let sheets = children(of: window).filter {
                stringValue(attribute: kAXRoleAttribute as CFString, element: $0) == kAXSheetRole as String
            }

            if sheets.isEmpty {
                roots.append(window)
            } else {
                roots.append(contentsOf: sheets)
            }
        }

        return roots
    }

    private func windows(for appElement: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)
        guard status == .success, let value, let windows = value as? [AXUIElement] else {
            return []
        }

        return windows
    }

    private func allDescendants(of root: AXUIElement) -> [AXUIElement] {
        var result: [AXUIElement] = []
        var queue: [AXUIElement] = [root]

        while !queue.isEmpty {
            let element = queue.removeFirst()
            result.append(element)
            queue.append(contentsOf: children(of: element))
        }

        return result
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard status == .success, let value, let children = value as? [AXUIElement] else {
            return []
        }

        return children
    }

    private func stringValue(attribute: CFString, element: AXUIElement) -> String? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success else {
            return nil
        }

        if let value = value as? String {
            return value
        }

        if let value = value as? NSNumber {
            return value.stringValue
        }

        return nil
    }

    private func actionNames(of element: AXUIElement) -> [String] {
        var value: CFArray?
        let status = AXUIElementCopyActionNames(element, &value)
        guard status == .success, let value else {
            return []
        }

        return value as? [String] ?? []
    }

    private func frame(of element: AXUIElement) -> CGRect? {
        guard let positionValue = valueFor(attribute: kAXPositionAttribute as CFString, element: element),
              let sizeValue = valueFor(attribute: kAXSizeAttribute as CFString, element: element),
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else {
            return nil
        }

        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue((positionValue as! AXValue), .cgPoint, &point),
              AXValueGetValue((sizeValue as! AXValue), .cgSize, &size)
        else {
            return nil
        }

        return CGRect(origin: point, size: size)
    }

    private func valueFor(attribute: CFString, element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success else {
            return nil
        }

        return value
    }

    private func click(point: CGPoint, clickState: Int64 = 1) {
        let move = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)

        down?.setIntegerValueField(.mouseEventClickState, value: clickState)
        up?.setIntegerValueField(.mouseEventClickState, value: clickState)
        move?.post(tap: .cghidEventTap)
        usleep(100_000)
        down?.post(tap: .cghidEventTap)
        usleep(80_000)
        up?.post(tap: .cghidEventTap)
    }

    private func doubleClick(point: CGPoint) {
        click(point: point, clickState: 1)
        usleep(120_000)
        click(point: point, clickState: 2)
    }

    private func invokeSystemEvents(_ script: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let stderr = Pipe()
        process.standardError = stderr
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            _ = stderr.fileHandleForReading.readDataToEndOfFile()
            throw FolderitError.pathApplyFailed(.injectionFailed)
        }
    }

    private func validateBundleIdentifierForAppleScript(_ bundleIdentifier: String) throws {
        let pattern = #"^[A-Za-z0-9][A-Za-z0-9.-]*$"#
        guard bundleIdentifier.range(of: pattern, options: .regularExpression) != nil else {
            throw FolderitError.pathApplyFailed(.unsupportedDialog)
        }
    }

    private func activateApplicationIfPossible(bundleIdentifier: String) {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first?.activate()
    }
}
