import AppKit
import ApplicationServices
import FolderitDomain

public struct PathTransferService: PathTransferServing, Sendable {
    public static let eventTag: Int64 = 0x465357494E47

    public init() {}

    public func applyDirectory(_ url: URL, to dialog: DialogContext) async throws {
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
            throw FolderitError.pathApplyFailed(.targetPathMissing)
        }
        try await navigate(to: URL(fileURLWithPath: url.path, isDirectory: true), in: dialog)
    }

    @MainActor
    public func navigate(to url: URL, in dialog: DialogContext) async throws {
        let destination = try Self.destination(for: url, in: dialog)
        let target = destination.directory
        let panel = try await wait(in: dialog) { $0 }
        // Preserve user-owned modal UI, including an already open Go to Folder.
        guard panel.nestedSheet == nil else { throw FolderitError.pathApplyFailed(.dialogUnavailable) }
        let originalName = panel.control("saveAsNameTextField").flatMap { AX.string($0, "AXValue") }
        var ownedSheet: AXUIElement?
        defer {
            // On timeout/cancellation close *only* our own Go sheet by its AX button.
            if let ownedSheet, let stillOpen = panel.nestedSheet, CFEqual(stillOpen, ownedSheet),
               let close = AX.first(in: stillOpen, where: { AX.string($0, "AXIdentifier") == "CloseButton" }) {
                AXUIElementPerformAction(close, kAXPressAction as CFString)
            }
        }

        try post(key: 5, flags: [.maskCommand, .maskShift], to: dialog)
        let field: AXUIElement = try await wait(in: dialog) { current in
            guard let sheet = current.nestedSheet, AX.string(sheet, "AXIdentifier") == "GoToWindow" else { return nil }
            ownedSheet = sheet
            return AX.children(sheet).first { AX.string($0, "AXIdentifier") == "PathTextField" }
        }
        let path = target.path != "/" ? target.path + "/" : target.path
        guard AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, path as CFString) == .success
        else { throw FolderitError.pathApplyFailed(.injectionFailed) }

        // Wait for the *selected* completion's full path. Text in the input
        // alone is not evidence: AppKit resolves completions asynchronously.
        let _: Bool = try await wait(in: dialog) { current in
            guard let sheet = current.nestedSheet, let ownedSheet, CFEqual(sheet, ownedSheet) else {
                throw FolderitError.pathApplyFailed(.dialogUnavailable)
            }
            guard Self.hasSelectedCompletion(target, sheet: sheet) else { return nil }
            try post(key: 36, flags: [], to: dialog, requiring: sheet)
            return true
        }

        let _: Bool = try await wait(in: dialog) { current in
            guard current.nestedSheet == nil else { return nil }
            if let originalName, current.control("saveAsNameTextField").flatMap({ AX.string($0, "AXValue") }) != originalName {
                throw FolderitError.pathApplyFailed(.injectionFailed)
            }
            guard let popup = current.control("where popup"), let displayed = AX.string(popup, "AXValue") else { return nil }
            let expected = [target.lastPathComponent, FileManager.default.displayName(atPath: target.path)]
            return expected.contains(displayed) ? true : nil
        }
        if let file = destination.selection { try await selectFile(file, in: dialog) }
    }

    static func destination(for url: URL, in dialog: DialogContext) throws -> (directory: URL, selection: URL?) {
        guard dialog.kind != .unknown else { throw FolderitError.pathApplyFailed(.unsupportedDialog) }
        let values: URLResourceValues
        do {
            values = try url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        } catch let error as CocoaError where [.fileNoSuchFile, .fileReadNoSuchFile].contains(error.code) {
            throw FolderitError.pathApplyFailed(.targetPathMissing)
        }
        let isFolder = values.isDirectory == true && (values.isPackage != true || url.hasDirectoryPath)
        if isFolder { return (url.standardizedFileURL, nil) }
        guard dialog.kind != .chooseDirectory,
              dialog.kind != .openPanel || dialog.allowedFileExtensions?.contains(url.pathExtension.lowercased()) != false
        else { throw FolderitError.pathApplyFailed(.unsupportedDialog) }
        return (url.deletingLastPathComponent().standardizedFileURL,
                dialog.kind == .openPanel ? url.standardizedFileURL : nil)
    }

    @MainActor
    private func selectFile(_ target: URL, in dialog: DialogContext) async throws {
        // Go to Folder can select even disallowed files on macOS. Instead,
        // let AppKit process one ordinary click in the destination directory.
        let item: AXUIElement = try await wait(in: dialog) { panel in
            AX.first(in: panel.root, descend: { AX.string($0, "AXRole") != "AXColumn" }, where: {
                Self.representsFile($0, url: target)
            })
        }
        _ = try currentPanel(dialog)
        Self.revealFileIfNeeded(item)
        let point: CGPoint = try await wait(in: dialog) { _ in
            guard let frame = AX.frame(item), frame.width > 0, frame.height > 0 else { return nil }
            let point = CGPoint(x: frame.midX, y: frame.midY)
            let system = AXUIElementCreateSystemWide()
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success,
                  let hit else { return nil }
            var node: AXUIElement? = hit
            for _ in 0..<5 {
                guard let current = node else { break }
                if CFEqual(current, item) || Self.representsFile(current, url: target) { return point }
                if AX.string(current, "AXRole") == "AXCell",
                   AX.first(in: current, where: { Self.representsFile($0, url: target) }) != nil { return point }
                node = AX.element(current, "AXParent")
            }
            return nil
        }
        guard let down = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        else { throw FolderitError.pathApplyFailed(.injectionFailed) }
        _ = try currentPanel(dialog)
        for event in [down, up] {
            event.setIntegerValueField(.mouseEventClickState, value: 1)
            event.setIntegerValueField(.eventSourceUserData, value: Self.eventTag)
            event.post(tap: .cghidEventTap)
        }
        do {
            let _: Bool = try await wait(in: dialog) { panel in
                Self.selectedFile(target, panel: panel) ? true : nil
            }
        } catch FolderitError.pathApplyFailed(.injectionFailed) {
            // Only classify rejection after clicking the exact row, while the
            // same foreground panel and file are still observable.
            let panel = try currentPanel(dialog)
            guard FileManager.default.fileExists(atPath: target.path) else {
                throw FolderitError.pathApplyFailed(.targetPathMissing)
            }
            guard panel.nestedSheet == nil, Self.representsFile(item, url: target) else {
                throw FolderitError.pathApplyFailed(.injectionFailed)
            }
            let selected = (AX.value(item, "AXSelected") as? NSNumber)?.boolValue
            let confirm = AX.element(panel.root, "AXDefaultButton") ?? panel.control("OKButton")
            let enabled = confirm.flatMap { (AX.value($0, "AXEnabled") as? NSNumber)?.boolValue }
            throw FolderitError.pathApplyFailed(Self.unconfirmedFileClick(selected: selected, confirmationEnabled: enabled))
        }
    }

    static func unconfirmedFileClick(selected: Bool?, confirmationEnabled: Bool?) -> PathApplyFailureReason {
        if selected == false || confirmationEnabled == false { return .fileSelectionRejected }
        return .injectionFailed
    }

    private static func representsFile(_ element: AXUIElement, url: URL) -> Bool {
        guard let itemURL = AX.value(element, "AXURL") as? URL, itemURL.isFileURL else { return false }
        return (itemURL as NSURL).filePathURL?.standardizedFileURL.path == url.path
    }

    /// The AppKit list exposes offscreen text fields and rows but may not
    /// implement AXScrollToVisible on either. Its scrollbar supports AXValue.
    /// Reveal the row, then let selectFile independently hit-test the new position.
    private static func revealFileIfNeeded(_ item: AXUIElement) {
        guard let rect = AX.frame(item) else { return }
        var content = item
        while let parent = AX.element(content, "AXParent") {
            defer { content = parent }
            guard AX.string(parent, "AXRole") == "AXScrollArea" else { continue }
            guard let viewport = AX.frame(parent), let bounds = AX.frame(content) else { return }
            let point = CGPoint(x: rect.midX, y: rect.midY)
            guard !viewport.contains(point) else { return }
            if AXUIElementPerformAction(item, "AXScrollToVisible" as CFString) == .success { return }
            func center(_ barName: String, position: CGFloat, viewportStart: CGFloat,
                        viewportLength: CGFloat, contentLength: CGFloat) {
                guard let bar = AX.element(parent, barName),
                      let value = AX.value(bar, "AXValue") as? NSNumber,
                      let next = scrollFraction(current: value.doubleValue, position: position,
                                                viewportStart: viewportStart, viewportLength: viewportLength,
                                                contentLength: contentLength) else { return }
                AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: next))
            }
            center("AXVerticalScrollBar", position: point.y, viewportStart: viewport.minY,
                   viewportLength: viewport.height, contentLength: bounds.height)
            center("AXHorizontalScrollBar", position: point.x, viewportStart: viewport.minX,
                   viewportLength: viewport.width, contentLength: bounds.width)
            return
        }
    }

    static func scrollFraction(current: Double, position: Double, viewportStart: Double,
                               viewportLength: Double, contentLength: Double) -> Double? {
        guard viewportLength > 0, contentLength > viewportLength,
              !(viewportStart..<(viewportStart + viewportLength)).contains(position) else { return nil }
        let delta = position - (viewportStart + viewportLength / 2)
        return min(1, max(0, current + delta / (contentLength - viewportLength)))
    }

    private static func hasSelectedCompletion(_ target: URL, sheet: AXUIElement) -> Bool {
        guard let table = AX.first(in: sheet, where: { AX.string($0, "AXRole") == "AXTable" }),
              let rows = AX.value(table, "AXSelectedRows") as? [AXUIElement] else { return false }
        return rows.contains { row in
            AX.first(in: row, where: { element in
                guard AX.string(element, "AXRole") == "AXList",
                      let path = AX.string(element, "AXIdentifier"), path.hasPrefix("/") else { return false }
                return URL(fileURLWithPath: path).standardizedFileURL.path == target.path
            }) != nil
        }
    }

    private static func selectedFile(_ target: URL, panel: StandardFilePanel) -> Bool {
        guard let confirm = AX.element(panel.root, "AXDefaultButton") ?? panel.control("OKButton"),
              (AX.value(confirm, "AXEnabled") as? NSNumber)?.boolValue == true else { return false }
        // A disabled file can still appear in the browser. Require both an
        // enabled confirmation button and the exact selected row's file URL.
        return AX.first(in: panel.root, descend: { element in
            !["AXRow", "AXColumn", "AXCell"].contains(AX.string(element, "AXRole") ?? "")
        }, where: { container in
            let selected = (AX.value(container, "AXSelectedRows") as? [AXUIElement])
                ?? (AX.value(container, "AXSelectedChildren") as? [AXUIElement]) ?? []
            return selected.contains { item in
                AX.first(in: item, where: { element in
                    guard let url = AX.value(element, "AXURL") as? URL, url.isFileURL else { return false }
                    return (url as NSURL).filePathURL?.standardizedFileURL.path == target.path
                }) != nil
            }
        }) != nil
    }

    @MainActor
    private func currentPanel(_ dialog: DialogContext) throws -> StandardFilePanel {
        try Task.checkCancellation()
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == dialog.ownerPID,
              let panel = StandardFilePanel.focused(pid: dialog.ownerPID),
              panel.id == dialog.id
        else { throw FolderitError.pathApplyFailed(.dialogUnavailable) }
        return panel
    }

    @MainActor
    private func wait<T>(in dialog: DialogContext, for result: (StandardFilePanel) throws -> T?) async throws -> T {
        let deadline = ContinuousClock.now + .seconds(2)
        repeat {
            try Task.checkCancellation()
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == dialog.ownerPID else {
                throw FolderitError.pathApplyFailed(.dialogUnavailable)
            }
            // AppKit briefly withholds AXFocusedWindow during a sheet transition.
            // Retry a missing node, but never bind a replacement dialog to this task.
            if let panel = StandardFilePanel.focused(pid: dialog.ownerPID) {
                guard panel.id == dialog.id else { throw FolderitError.pathApplyFailed(.dialogUnavailable) }
                if let value = try result(panel) { return value }
            }
            try await Task.sleep(for: .milliseconds(45))
        } while ContinuousClock.now < deadline
        throw FolderitError.pathApplyFailed(.injectionFailed)
    }

    @MainActor
    private func post(key: CGKeyCode, flags: CGEventFlags, to dialog: DialogContext, requiring sheet: AXUIElement? = nil) throws {
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)
        else { throw FolderitError.pathApplyFailed(.injectionFailed) }
        let nested = try currentPanel(dialog).nestedSheet
        if let sheet {
            guard let nested, CFEqual(nested, sheet) else { throw FolderitError.pathApplyFailed(.dialogUnavailable) }
        } else if nested != nil {
            throw FolderitError.pathApplyFailed(.dialogUnavailable)
        }
        for event in [down, up] {
            event.flags = flags
            event.setIntegerValueField(.eventSourceUserData, value: Self.eventTag)
            event.post(tap: .cghidEventTap)
        }
    }
}
