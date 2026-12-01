import AppKit
import ApplicationServices
import FolderitDomain

/// Public Accessibility attributes on the foreground AppKit open/save panel.
/// A sheet is a child of the focused document window, not necessarily an AXWindow.
struct StandardFilePanel {
    let root: AXUIElement
    let window: AXUIElement
    let pid: pid_t

    var id: String { "\(pid)-panel-\(CFHash(root))" }

    static func focused(pid: pid_t) -> StandardFilePanel? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        guard let window = AX.element(app, "AXFocusedWindow") else { return nil }
        // Focus can lie inside a nested Go to Folder sheet. Walk up only within
        // this window and inspect direct sheets; never search unrelated windows.
        var candidates = [window] + AX.children(window).filter { AX.string($0, "AXRole") == "AXSheet" }
        if let parent = AX.element(window, "AXParent") { candidates.append(parent) }
        for candidate in candidates {
            if ["open-panel", "save-panel"].contains(AX.string(candidate, "AXIdentifier") ?? "") {
                return Self(root: candidate, window: window, pid: pid)
            }
        }
        return nil
    }

    var nestedSheet: AXUIElement? { AX.children(root).first { AX.string($0, "AXRole") == "AXSheet" } }

    func control(_ identifier: String) -> AXUIElement? {
        AX.first(in: root, descend: { element in
            ["AXSheet", "AXWindow", "AXGroup", "AXSplitGroup", "AXLayoutArea"].contains(AX.string(element, "AXRole") ?? "")
        }) { AX.string($0, "AXIdentifier") == identifier }
    }

    private var fileBrowser: AXUIElement? {
        AX.first(in: root, descend: { element in
            !["AXOutline", "AXTable", "AXList", "AXRow", "AXColumn"].contains(AX.string(element, "AXRole") ?? "")
        }, where: { element in
            ["ListView", "IconView", "ColumnView"].contains(AX.string(element, "AXIdentifier") ?? "")
        })
    }

    /// Some hosts display the active type filter as a list of extension globs
    /// in an accessory control. AppKit does not publish allowedContentTypes
    /// as an Accessibility attribute. Never infer a filter from visible files.
    var allowedFileExtensions: Set<String>? {
        var extensions: Set<String>?
        _ = AX.first(in: root, descend: { element in
            ["AXSheet", "AXWindow", "AXGroup", "AXSplitGroup", "AXLayoutArea"].contains(AX.string(element, "AXRole") ?? "")
        }, where: { element in
            guard AX.string(element, "AXRole") == "AXPopUpButton",
                  AX.string(element, "AXIdentifier") != "where popup",
                  let title = AX.string(element, "AXValue"),
                  let result = Self.extensionFilter(in: title)
            else { return false }
            extensions = result
            return true
        })
        return extensions
    }

    static func extensionFilter(in title: String) -> Set<String>? {
        guard let match = title.firstMatch(of: /\((\*\.[A-Za-z0-9]+(?:[ ,;]+\*\.[A-Za-z0-9]+)*)\)\s*$/) else { return nil }
        return Set(match.1.split(whereSeparator: { $0 == " " || $0 == "," || $0 == ";" })
            .map { String($0.dropFirst(2)).lowercased() })
    }

    var kind: DialogKind {
        if AX.string(root, "AXIdentifier") == "save-panel" { return .savePanel }
        let action = AX.element(root, "AXDefaultButton") ?? control("OKButton")
        let label = action.flatMap { AX.string($0, "AXTitle") } ?? ""
        if DialogWindowSemantics.inferKind(title: nil, role: "AXSheet", subrole: nil, buttonTitles: [label]) == .chooseDirectory {
            return .chooseDirectory
        }
        // A default-titled directory picker also says “Open”. In that picker
        // AppKit enables confirmation for the current directory with zero selected
        // file rows. A files-only picker requires an explicit selection.
        if let action, (AX.value(action, "AXEnabled") as? NSNumber)?.boolValue == true,
           let browser = fileBrowser,
           let selected = (AX.value(browser, "AXSelectedRows") as? [AXUIElement])
                ?? (AX.value(browser, "AXSelectedChildren") as? [AXUIElement]),
           selected.isEmpty {
            return .chooseDirectory
        }
        return .openPanel
    }
}

enum AX {
    static func value(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    static func string(_ element: AXUIElement, _ key: String) -> String? { value(element, key) as? String }

    static func element(_ element: AXUIElement, _ key: String) -> AXUIElement? {
        guard let value = value(element, key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func children(_ element: AXUIElement) -> [AXUIElement] { value(element, "AXChildren") as? [AXUIElement] ?? [] }

    static func first(in root: AXUIElement, descend: (AXUIElement) -> Bool = { _ in true }, where match: (AXUIElement) -> Bool) -> AXUIElement? {
        var pending = [root]
        var index = 0
        while index < pending.count {
            let element = pending[index]
            index += 1
            if match(element) { return element }
            if descend(element) { pending.append(contentsOf: children(element)) }
        }
        return nil
    }

    static func frame(_ element: AXUIElement) -> CGRect? {
        guard let value = value(element, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        guard AXValueGetValue(value as! AXValue, .cgRect, &rect) else { return nil }
        return rect
    }
}
