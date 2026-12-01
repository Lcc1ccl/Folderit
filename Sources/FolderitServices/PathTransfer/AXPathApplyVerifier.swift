import ApplicationServices
import FolderitDomain
import Foundation

public struct PathApplyVerification: Equatable, Sendable {
    public enum Status: String, Equatable, Sendable {
        case verified
        case unverified
    }

    public let status: Status
    public let method: String
    public let observedValue: String?
    public let reason: String?

    public init(status: Status, method: String, observedValue: String? = nil, reason: String? = nil) {
        self.status = status
        self.method = method
        self.observedValue = observedValue
        self.reason = reason
    }

    public static func verified(method: String, observedValue: String?) -> PathApplyVerification {
        PathApplyVerification(status: .verified, method: method, observedValue: observedValue)
    }

    public static func unverified(method: String, observedValue: String?, reason: String) -> PathApplyVerification {
        PathApplyVerification(status: .unverified, method: method, observedValue: observedValue, reason: reason)
    }
}

public protocol PathApplyVerifying: Sendable {
    func verifyDirectory(_ url: URL, in dialog: DialogContext) async -> PathApplyVerification
}

public struct AXPathApplyVerifier: PathApplyVerifying {
    private let sleeper: any PathTransferSleeping
    private let maxAttempts: Int
    private let logger = Log()

    public init(
        sleeper: any PathTransferSleeping = TaskPathTransferSleeper(milliseconds: 100),
        maxAttempts: Int = 5
    ) {
        self.sleeper = sleeper
        self.maxAttempts = maxAttempts
    }

    public func verifyDirectory(_ url: URL, in dialog: DialogContext) async -> PathApplyVerification {
        let targetPath = NSString(string: url.path).standardizingPath
        var lastObservedValue: String?

        if dialog.kind == .savePanel {
            let appElement = AXUIElementCreateApplication(dialog.ownerPID)
            for attempt in 0..<maxAttempts {
                if attempt > 0 {
                    await sleeper.sleep()
                }

                let observedValues = savePanelObservedValues(
                    for: appElement,
                    dialogTitle: dialog.title,
                    dialogFrame: dialog.frame
                )
                if let firstObserved = observedValues.first?.value {
                    lastObservedValue = firstObserved
                }
                if !observedValues.isEmpty {
                    await logger.record(.info, "path_apply_verifier_observed", metadata: [
                        "dialogID": dialog.id,
                        "kind": dialog.kind.rawValue,
                        "attempt": "\(attempt)",
                        "sources": observedValues.map { $0.source }.joined(separator: ","),
                        "values": observedValues.map { $0.value }.joined(separator: " | "),
                        "targetPath": targetPath,
                    ])
                    for observed in observedValues where NSString(string: observed.value).standardizingPath.localizedStandardCompare(targetPath) == .orderedSame || observed.value.localizedStandardCompare(targetPath) == .orderedSame {
                        await logger.record(.info, "path_apply_verifier_match", metadata: [
                            "dialogID": dialog.id,
                            "kind": dialog.kind.rawValue,
                            "attempt": "\(attempt)",
                            "source": observed.source,
                            "value": observed.value,
                            "targetPath": targetPath,
                        ])
                        return .verified(method: observed.source, observedValue: observed.value)
                    }
                }
            }

            return .unverified(
                method: "ax_savepanel_path_fields",
                observedValue: lastObservedValue,
                reason: "location_not_observed_or_mismatched"
            )
        }

        for attempt in 0..<maxAttempts {
            if attempt > 0 {
                await sleeper.sleep()
            }

            let observedValues = currentObservedValues(for: dialog)
            if let firstObserved = observedValues.first?.value {
                lastObservedValue = firstObserved
            }
            if !observedValues.isEmpty {
                await logger.record(.info, "path_apply_verifier_observed", metadata: [
                    "dialogID": dialog.id,
                    "kind": dialog.kind.rawValue,
                    "attempt": "\(attempt)",
                    "sources": observedValues.map { $0.source }.joined(separator: ","),
                    "values": observedValues.map { $0.value }.joined(separator: " | "),
                    "targetPath": targetPath,
                ])
            }

            for observed in observedValues {
                if Self.matchesObservedLocation(observed, targetPath: targetPath) {
                    await logger.record(.info, "path_apply_verifier_match", metadata: [
                        "dialogID": dialog.id,
                        "kind": dialog.kind.rawValue,
                        "attempt": "\(attempt)",
                        "source": observed.source,
                        "value": observed.value,
                        "targetPath": targetPath,
                    ])
                    return .verified(method: observed.source, observedValue: observed.value)
                }
            }
        }

        return .unverified(
            method: "ax_location_observation",
            observedValue: lastObservedValue,
            reason: "location_not_observed_or_mismatched"
        )
    }

    private func currentObservedValues(for dialog: DialogContext) -> [ObservedValue] {
        let appElement = AXUIElementCreateApplication(dialog.ownerPID)
        if dialog.kind == .savePanel {
            let saveValues = savePanelObservedValues(
                for: appElement,
                dialogTitle: dialog.title,
                dialogFrame: dialog.frame
            )
            if !saveValues.isEmpty {
                return saveValues
            }
        }

        var aggregated: [ObservedValue] = []

        let candidates = windows(for: appElement)
            .map { element -> WindowCandidate in
                let role = stringValue(attribute: kAXRoleAttribute as CFString, element: element)
                let subrole = stringValue(attribute: kAXSubroleAttribute as CFString, element: element)
                let title = stringValue(attribute: kAXTitleAttribute as CFString, element: element)
                let buttonTitles = actionButtonTitles(in: element)
                let frame = frameValue(for: element) ?? dialog.frame

                let score = DialogWindowSemantics.matchScore(
                    snapshotTitle: dialog.title,
                    snapshotBounds: dialog.frame,
                    role: role,
                    subrole: subrole,
                    title: title,
                    buttonTitles: buttonTitles,
                    frame: frame
                )
                return WindowCandidate(element: element, score: score)
            }
            .filter { $0.score > 0 }
            .sorted { lhs, rhs in lhs.score > rhs.score }

        for candidate in candidates {
            for root in dialogRoots(from: candidate.element) {
                let values = observedValues(in: root)
                if !values.isEmpty {
                    aggregated.append(contentsOf: values)
                }
            }
        }

        if let focusedWindow = focusedWindow(for: appElement) {
            for root in dialogRoots(from: focusedWindow) {
                let focusedValues = observedValues(in: root)
                if !focusedValues.isEmpty {
                    aggregated.append(contentsOf: focusedValues)
                }
            }
        }

        return aggregated
    }

    private func savePanelObservedValues(for appElement: AXUIElement, dialogTitle: String?, dialogFrame: CGRect) -> [ObservedValue] {
        let allWindows = windows(for: appElement)
        let preferredWindows = allWindows
            .compactMap { window -> WindowCandidate? in
                let score = dialogMatchScore(for: window, dialogTitle: dialogTitle, dialogFrame: dialogFrame)
                guard score > 0 else { return nil }
                return WindowCandidate(element: window, score: score)
            }
            .sorted { lhs, rhs in lhs.score > rhs.score }

        var results: [ObservedValue] = []
        for candidate in preferredWindows {
            for root in dialogRoots(from: candidate.element) {
                for element in allDescendants(of: root) {
                    if stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXTextFieldRole as String,
                       let value = stringValue(attribute: kAXValueAttribute as CFString, element: element),
                       !value.isEmpty,
                       (value.contains("/") || value.hasPrefix("~"))
                    {
                        results.append(ObservedValue(value: value, source: "ax_savepanel_direct_path_field"))
                    }
                }
            }
        }

        return results
    }

    private func dialogMatchScore(for window: AXUIElement, dialogTitle: String?, dialogFrame: CGRect) -> Int {
        let role = stringValue(attribute: kAXRoleAttribute as CFString, element: window)
        let subrole = stringValue(attribute: kAXSubroleAttribute as CFString, element: window)
        let title = stringValue(attribute: kAXTitleAttribute as CFString, element: window)
        let frame = frameValue(for: window) ?? dialogFrame
        return DialogWindowSemantics.matchScore(
            snapshotTitle: dialogTitle,
            snapshotBounds: dialogFrame,
            role: role,
            subrole: subrole,
            title: title,
            buttonTitles: actionButtonTitles(in: window),
            frame: frame
        )
    }

    private func savePanelObservedValues(in roots: [AXUIElement]) -> [ObservedValue] {
        var results: [ObservedValue] = []

        for root in roots {
            for element in allDescendants(of: root) {
                if stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXTextFieldRole as String,
                   let value = stringValue(attribute: kAXValueAttribute as CFString, element: element),
                   !value.isEmpty,
                   (value.contains("/") || value.hasPrefix("~"))
                {
                    results.append(ObservedValue(value: value, source: "ax_savepanel_direct_path_field"))
                }
            }
        }

        return results
    }

    private func focusedWindow(for appElement: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value)
        guard status == .success, let value else {
            return nil
        }

        return (value as! AXUIElement)
    }

    private func observedValues(in root: AXUIElement) -> [ObservedValue] {
        var queue: [AXUIElement] = [root]
        var results: [ObservedValue] = []

        while !queue.isEmpty {
            let element = queue.removeFirst()
            let role = stringValue(attribute: kAXRoleAttribute as CFString, element: element)
            let title = stringValue(attribute: kAXTitleAttribute as CFString, element: element) ?? ""
            let value = stringValue(attribute: kAXValueAttribute as CFString, element: element)

            if role == kAXPopUpButtonRole as String {
                let isLocationTitled =
                    title.localizedCaseInsensitiveContains("位置")
                    || title.localizedCaseInsensitiveContains("where")
                    || title.localizedCaseInsensitiveContains("location")

                if isLocationTitled, let value, !value.isEmpty {
                    results.append(ObservedValue(value: value, source: "ax_location_popup_last_component"))
                }
            } else if role == kAXTextFieldRole as String, let value, !value.isEmpty {
                results.append(ObservedValue(value: value, source: "ax_text_field_path_match"))
            } else if role == kAXPopUpButtonRole as String, let value, !value.isEmpty {
                results.append(ObservedValue(value: value, source: "ax_popup_value_fallback"))
            } else if role == kAXStaticTextRole as String, let value, !value.isEmpty, value.contains("/") {
                results.append(ObservedValue(value: value, source: "ax_static_text_path_match"))
            }

            queue.append(contentsOf: children(of: element))
        }

        return results
    }

    private func windows(for appElement: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(appElement, kAXWindowsAttribute as CFString, &value)
        guard status == .success, let value, let windows = value as? [AXUIElement] else {
            return []
        }

        return windows
    }

    private func children(of element: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &value)
        guard status == .success, let value, let children = value as? [AXUIElement] else {
            return []
        }

        return children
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

    private func actionButtonTitles(in root: AXUIElement) -> [String] {
        allDescendants(of: root).compactMap { element in
            guard stringValue(attribute: kAXRoleAttribute as CFString, element: element) == kAXButtonRole as String else {
                return nil
            }

            if let title = stringValue(attribute: kAXTitleAttribute as CFString, element: element), !title.isEmpty {
                return title
            }

            if let description = stringValue(attribute: kAXDescriptionAttribute as CFString, element: element), !description.isEmpty {
                return description
            }

            return nil
        }
    }

    private func dialogRoots(from window: AXUIElement) -> [AXUIElement] {
        let sheets = children(of: window).filter {
            stringValue(attribute: kAXRoleAttribute as CFString, element: $0) == kAXSheetRole as String
        }

        return sheets.isEmpty ? [window] : sheets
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

    private static func matchesObservedLocation(_ observed: ObservedValue, targetPath: String) -> Bool {
        let observedStandardized = NSString(string: observed.value).standardizingPath
        let targetURL = URL(fileURLWithPath: targetPath)
        let targetName = targetURL.lastPathComponent.isEmpty ? targetPath : targetURL.lastPathComponent
        let homePath = FileManager.default.homeDirectoryForCurrentUser.path
        let tildePath = targetPath.replacingOccurrences(of: homePath, with: "~")

        if observedStandardized.localizedStandardCompare(targetPath) == .orderedSame
            || observed.value.localizedStandardCompare(targetPath) == .orderedSame
            || observed.value.localizedStandardCompare(tildePath) == .orderedSame
        {
            return true
        }

        if observed.source == "ax_location_popup_last_component"
            || observed.source == "ax_popup_value_fallback"
        {
            return observed.value.localizedStandardCompare(targetName) == .orderedSame
        }

        return false
    }
}

private struct WindowCandidate {
    let element: AXUIElement
    let score: Int
}

private struct ObservedValue {
    let value: String
    let source: String
}
