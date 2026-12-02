import AppKit
import ApplicationServices

// These AX references identify remote Finder objects. AX calls are synchronous and can
// run off the UI thread when resolving rows, while the tap only checks the cached focus.
struct FinderBrowserWindow: @unchecked Sendable {
    let pid: pid_t
    let window: AXUIElement
    let tab: AXUIElement?
    let title: String
    let frame: CGRect
    let fileFocus: AXUIElement?

    static let browserIDs: Set<String> = ["ListView", "IconView", "ColumnView", "GalleryView"]
    private static let containers: Set<String> = ["AXWindow", "AXGroup", "AXSplitGroup", "AXScrollArea"]

    static func read(pid: pid_t, readFocus: Bool = false) -> Self? {
        guard AXIsProcessTrusted(), NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.08)
        guard let window = AX.element(app, "AXFocusedWindow"),
              AX.string(window, "AXIdentifier") == "FinderWindow",
              AX.string(window, "AXSubrole") == "AXStandardWindow",
              let title = AX.string(window, "AXTitle"),
              let frame = AX.frame(window) else { return nil }
        let tabs = AX.children(window).first { AX.string($0, "AXRole") == "AXTabGroup" }
        var tab: AXUIElement?
        if let tabs {
            let selected = (AX.value(tabs, "AXTabs") as? [AXUIElement] ?? []).filter {
                (AX.value($0, "AXValue") as? NSNumber)?.boolValue == true
            }
            guard selected.count == 1 else { return nil }
            tab = selected[0]
        }
        let focus = readFocus ? AX.element(app, "AXFocusedUIElement") : nil
        let fileFocus = focus.flatMap { isFileFocus($0, in: window) ? $0 : nil }
        return Self(pid: pid, window: window, tab: tab, title: title, frame: frame, fileFocus: fileFocus)
    }

    private static func isFileFocus(_ focus: AXUIElement, in window: AXUIElement) -> Bool {
        if browserIDs.contains(AX.string(focus, "AXIdentifier") ?? "") {
            return AX.element(focus, "AXWindow").map { CFEqual($0, window) } == true
        }
        // Columns focus an AXList within the file browser. Editable controls, the
        // sidebar, and the Finder search field do not meet this ancestor check.
        guard AX.string(focus, "AXRole") == "AXList" else { return false }
        var parent = AX.element(focus, "AXParent")
        for _ in 0..<4 {
            guard let node = parent else { return false }
            if AX.string(node, "AXIdentifier") == "ColumnView" {
                return AX.element(node, "AXWindow").map { CFEqual($0, window) } == true
            }
            guard AX.string(node, "AXRole") == "AXScrollArea" else { return false }
            parent = AX.element(node, "AXParent")
        }
        return false
    }

    func sameTab(as other: Self) -> Bool {
        guard pid == other.pid, CFEqual(window, other.window) else { return false }
        switch (tab, other.tab) {
        case (nil, nil): return true
        case let (lhs?, rhs?): return CFEqual(lhs, rhs)
        default: return false
        }
    }

    func sameFolderView(as other: Self) -> Bool {
        sameTab(as: other) && title == other.title
    }

    func stillFrontmost() -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let currentWindow = AX.element(AXUIElementCreateApplication(pid), "AXFocusedWindow"),
              CFEqual(window, currentWindow) else { return false }
        return tab.map { (AX.value($0, "AXValue") as? NSNumber)?.boolValue == true } ?? true
    }

    func stillFocusedForTyping() -> Bool {
        guard let fileFocus, let latest = Self.read(pid: pid), sameFolderView(as: latest),
              let focused = AX.element(AXUIElementCreateApplication(pid), "AXFocusedUIElement") else { return false }
        return CFEqual(fileFocus, focused)
    }

    /// Finder exposes per-file URLs in each view. AX geometry can scroll a row into
    /// view without replacing a multiselection or opening a column for a folder.
    func scrollToItem(_ url: URL) async throws -> CGRect {
        try Task.checkCancellation()
        _ = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let current = Self.read(pid: pid), sameFolderView(as: current),
              let browser = AX.first(in: current.window, descend: {
                  Self.containers.contains(AX.string($0, "AXRole") ?? "")
              }, where: { Self.browserIDs.contains(AX.string($0, "AXIdentifier") ?? "") }) else {
            throw FinderSearchError.contextChanged
        }
        let browserID = AX.string(browser, "AXIdentifier")
        let documents: [AXUIElement]
        if browserID == "ColumnView" {
            let content = AX.children(browser).first { AX.string($0, "AXRole") == "AXScrollArea" }
            documents = content.map(AX.children)?.reversed().compactMap { column in
                AX.children(column).first { AX.string($0, "AXRole") == "AXList" }
            } ?? []
        } else {
            documents = [browser]
        }

        for document in documents {
            let list = browserID == "ListView"
            let rows = (AX.value(document, list ? "AXRows" : "AXChildren") as? [AXUIElement]) ?? []
            let path = url.standardizedFileURL.path
            let visible = AX.value(document, list ? "AXVisibleRows" : "AXVisibleChildren") as? [AXUIElement] ?? []
            let item: AXUIElement?
            if list {
                func filename(in row: AXUIElement) -> AXUIElement? {
                    AX.children(row).prefix(1).flatMap(AX.children).first { Self.path(of: $0) == path }
                }
                item = (visible + rows).lazy.filter { _ in !Task.isCancelled }.compactMap(filename).first
            } else if browserID == "ColumnView" {
                item = collectionItem(in: visible + rows, path: path)
            } else {
                let displayName = try url.resourceValues(forKeys: [.localizedNameKey]).localizedName
                let names = Set([url.lastPathComponent, displayName].compactMap { $0 })
                item = collectionItem(in: visible, path: path) ?? rows.lazy.compactMap {
                    self.sectionItem(in: $0, path: path, names: names)
                }.first
            }
            if let item, let viewport = AX.element(document, "AXParent"), AX.string(viewport, "AXRole") == "AXScrollArea" {
                return try await reveal(item: item, path: path, document: document, viewport: viewport, list: list)
            }
        }
        throw FinderSearchError.itemNotVisible
    }

    private func sectionItem(in section: AXUIElement, path: String, names: Set<String>) -> AXUIElement? {
        guard AX.string(section, "AXSubrole") == "AXSectionList" else {
            return collectionItem(in: [section], path: path)
        }
        // AXChildren in a Finder collection returns the materialized thumbnails.
        // Ranged access also exposes offscreen thumbnails and their geometry.
        var count = 0
        guard AXUIElementGetAttributeValueCount(section, "AXChildren" as CFString, &count) == .success else { return nil }
        var start = 0
        while start < count {
            guard !Task.isCancelled else { return nil }
            var slice: CFArray?
            guard AXUIElementCopyAttributeValues(section, "AXChildren" as CFString, start, min(20, count - start), &slice) == .success,
                  let children = slice as? [AXUIElement], !children.isEmpty else { return nil }
            // Finder can return fewer children than requested.
            start += children.count
            for child in children {
                guard !Task.isCancelled else { return nil }
                // Offscreen icon groups may expose a label and frame before
                // materializing their file URL. Use that frame only to scroll.
                if let id = AX.string(child, "AXIdentifier"), names.contains(id) { return child }
                if Self.path(of: child) == path { return child }
            }
        }
        return nil
    }

    private func collectionItem(in rows: [AXUIElement], path: String, depth: Int = 0) -> AXUIElement? {
        // Finder nests icons and gallery thumbnails under a section and a group.
        guard depth < 5 else { return nil }
        for row in rows {
            guard !Task.isCancelled else { return nil }
            if Self.path(of: row) == path { return row }
            if ["AXList", "AXGroup", "AXRow", "AXCell"].contains(AX.string(row, "AXRole") ?? ""),
               let item = collectionItem(in: AX.children(row), path: path, depth: depth + 1) { return item }
        }
        return nil
    }

    private static func path(of item: AXUIElement) -> String? {
        guard let url = AX.value(item, "AXURL") as? URL, url.isFileURL,
              let filePath = (url as NSURL).filePathURL else { return nil }
        return filePath.standardizedFileURL.path
    }

    private func reveal(item: AXUIElement, path: String, document: AXUIElement, viewport: AXUIElement, list: Bool) async throws -> CGRect {
        func validate() throws {
            try Task.checkCancellation()
            guard let current = Self.read(pid: pid), sameFolderView(as: current) else { throw FinderSearchError.contextChanged }
        }
        guard let itemFrame = AX.frame(item), !itemFrame.isEmpty,
              let documentFrame = AX.frame(document), var clip = AX.frame(viewport) else {
            throw FinderSearchError.itemNotVisible
        }
        let vertical = AX.element(viewport, "AXVerticalScrollBar")
        let horizontal = AX.element(viewport, "AXHorizontalScrollBar")
        if let bar = vertical.flatMap(AX.frame), bar.height > 0 {
            clip = clip.intersection(CGRect(x: clip.minX, y: bar.minY, width: clip.width, height: bar.height))
        } else if list, let header = AX.element(document, "AXHeader").flatMap(AX.frame) {
            clip = clip.intersection(CGRect(x: clip.minX, y: header.maxY, width: clip.width, height: clip.maxY - header.maxY))
        }
        if let bar = horizontal.flatMap(AX.frame), bar.width > 0 {
            clip = clip.intersection(CGRect(x: bar.minX, y: clip.minY, width: bar.width, height: clip.height))
        }
        clip = clip.intersection(frame)
        guard !clip.isEmpty else { throw FinderSearchError.itemNotVisible }

        for (bar, offset, extent, fits) in [
            (vertical, itemFrame.midY - clip.midY, documentFrame.height - clip.height, itemFrame.minY >= clip.minY && itemFrame.maxY <= clip.maxY),
            (horizontal, itemFrame.midX - clip.midX, documentFrame.width - clip.width, itemFrame.minX >= clip.minX && itemFrame.maxX <= clip.maxX),
        ] where !fits && extent > 0 {
            try validate()
            if let bar, let value = AX.value(bar, "AXValue") as? NSNumber {
                let next = min(1, max(0, value.doubleValue + Double(offset / extent)))
                guard AXUIElementSetAttributeValue(bar, "AXValue" as CFString, NSNumber(value: next)) == .success else {
                    throw FinderSearchError.itemNotVisible
                }
            }
        }
        let deadline = ContinuousClock.now + .milliseconds(240)
        repeat {
            try validate()
            let verifiedItem: AXUIElement?
            if Self.path(of: item) == path {
                verifiedItem = item
            } else {
                let children = AX.value(document, "AXVisibleChildren") as? [AXUIElement] ?? []
                verifiedItem = collectionItem(in: children, path: path)
            }
            if let visible = verifiedItem.flatMap(AX.frame)?.intersection(clip), !visible.isEmpty {
                return visible
            }
            try await Task.sleep(for: .milliseconds(20))
        } while ContinuousClock.now < deadline
        throw FinderSearchError.itemNotVisible
    }
}
