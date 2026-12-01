import AppKit
import FolderitDomain

/// A nonactivating panel takes keyboard focus only while the user edits the search field.
/// The owning application remains frontmost, including while a query is running.
@MainActor
public final class SearchOverlayController: NSObject, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    public var onExpand: (() -> Void)?
    public var onQueryChanged: ((String) -> Void)?
    public var onSelect: ((URL) -> Void)?
    public var onCollapse: (() -> Void)?
    public var onRetry: (() -> Void)?
    public private(set) var isExpanded = false
    public var isVisible: Bool { panel.isVisible }

    private let panel = SearchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: true)
    private let surface = SearchSurface()
    private let body = NSView()
    private let field = ClickSearchField()
    private let searchGlyph = SearchGlyph()
    private let clearQuery = NSButton()
    private let table = ResultsTable()
    private let scroll = NSScrollView()
    private let note = NSTextField(wrappingLabelWithString: "")
    private let noteIcon = NSImageView()
    private let progress = NSProgressIndicator()
    private let retry = NSButton(title: "重试", target: nil, action: nil)
    private let footer = ShortcutFooter()
    private let divider = NSBox()
    private let barHeight: CGFloat = 44
    private var dialog: DialogContext?
    private var rows: [SearchRow] = []
    private var status: SearchOverlayStatus?
    private var showsProgress = false
    private var returningKeyboardToHost = false

    public override init() {
        super.init()
        panel.title = "Folderit"
        panel.setAccessibilityLabel("Folderit")
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.animationBehavior = .none
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovable = false

        surface.wantsLayer = true
        surface.layer?.cornerRadius = 13
        surface.layer?.cornerCurve = .continuous
        surface.layer?.masksToBounds = true
        panel.contentView = surface
        body.wantsLayer = true

        field.placeholderString = "搜索文件或文件夹"
        field.setAccessibilityLabel("搜索文件或文件夹")
        field.setAccessibilityIdentifier("Folderit.Search")
        field.delegate = self
        field.setAccessibilityHelp("输入名称搜索，用上下方向键选择，回车定位，Esc 收起。")
        field.font = .systemFont(ofSize: 14)
        field.isBezeled = false
        field.drawsBackground = false
        if let cell = field.cell as? NSSearchFieldCell {
            cell.searchButtonCell = nil
            cell.cancelButtonCell = nil
        }
        searchGlyph.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        searchGlyph.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        searchGlyph.contentTintColor = SearchSurface.tint
        searchGlyph.setAccessibilityHidden(true)
        surface.addSubview(searchGlyph)
        field.focusRingType = .none
        field.sendsWholeSearchString = false
        field.sendsSearchStringImmediately = true
        field.onPress = { [weak self] in self?.focusSearchField() }
        panel.onMouseDown = { [weak self] screenPoint in
            guard let self else { return }
            let location = panel.convertPoint(fromScreen: screenPoint)
            let fieldFrame = field.convert(field.bounds, to: nil)
            if fieldFrame.contains(location) {
                expand()
            } else if abs(location.y - fieldFrame.midY) < barHeight / 2 {
                focusSearchField()
            }
        }
        panel.onEscape = { [weak self] in self?.collapse() }
        panel.onKeyChanged = { [weak self] key in
            guard let self else { return }
            surface.setEditing(key)
            if !key, isExpanded, !returningKeyboardToHost { collapse() }
        }
        field.wantsLayer = true
        surface.addSubview(field)
        clearQuery.isBordered = false
        clearQuery.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)
        clearQuery.imagePosition = .imageOnly
        clearQuery.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        clearQuery.contentTintColor = .secondaryLabelColor
        clearQuery.toolTip = "清除搜索"
        clearQuery.setAccessibilityLabel("清除搜索")
        clearQuery.setAccessibilityIdentifier("Folderit.ClearSearch")
        clearQuery.target = self
        clearQuery.action = #selector(clearSearch)
        surface.addSubview(clearQuery)
        surface.addSubview(body)

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Path"))
        column.resizingMask = .autoresizingMask
        table.addTableColumn(column)
        table.headerView = nil
        table.style = .plain
        table.intercellSpacing = .zero
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .regular
        table.allowsEmptySelection = true
        table.focusRingType = .none
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.delegate = self
        table.dataSource = self
        table.target = self
        table.action = #selector(clickResult)
        table.onReturn = { [weak self] in
            guard let self else { return }
            select(row: table.selectedRow)
        }
        table.setAccessibilityLabel("搜索位置")
        column.title = "位置"
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        body.addSubview(scroll)

        note.font = .systemFont(ofSize: 12)
        note.textColor = .labelColor
        note.maximumNumberOfLines = 3
        note.wantsLayer = true
        note.setAccessibilityIdentifier("Folderit.SearchStatus")
        body.addSubview(note)
        noteIcon.setAccessibilityHidden(true)
        body.addSubview(noteIcon)
        progress.style = .spinning
        progress.controlSize = .small
        progress.isIndeterminate = true
        progress.isDisplayedWhenStopped = false
        progress.setAccessibilityHidden(true)
        body.addSubview(progress)
        retry.bezelStyle = .rounded
        retry.controlSize = .small
        retry.target = self
        retry.action = #selector(retrySearch)
        retry.setAccessibilityIdentifier("Folderit.RetrySearch")
        body.addSubview(retry)
        divider.boxType = .separator
        surface.addSubview(divider)
        body.addSubview(footer)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(accessibilityDisplayChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    public func show(dialog: DialogContext) {
        if self.dialog?.id != dialog.id {
            hide()
        }
        self.dialog = dialog
        field.placeholderString = dialog.kind == .chooseDirectory ? "搜索文件夹" : "搜索文件或文件夹"
        field.setAccessibilityLabel(field.placeholderString)
        layoutOverlay()
        if !panel.isVisible {
            panel.orderFrontRegardless()
            SearchSurface.reveal(field)
        }
    }

    public func update(finder: [URL], results: [URL], status: SearchOverlayStatus?) {
        let updated = SearchRow.sections(finder: finder, results: results)
        var firstNewResult: Int?
        if rows != updated {
            let selected = url(at: table.selectedRow)
            rows = updated
            table.reloadData()
            let preserved = selected.flatMap { rows.firstIndex(of: .item($0)) }
            let next = preserved ?? rows.firstIndex { $0.url != nil }
            if let next {
                table.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
                if preserved == nil { firstNewResult = next }
            }
        }
        let statusChanged = self.status != status
        self.status = status
        layoutOverlay()
        if isExpanded, let firstNewResult { table.scrollRowToVisible(firstNewResult) }
        if statusChanged, case .searchFailed = status { SearchSurface.reveal(note) }
        if statusChanged, case .navigationFailed = status { SearchSurface.reveal(note) }
        if statusChanged, panel.isKeyWindow, let status, status != .searching, status != .navigating {
            NSAccessibility.post(element: panel, notification: .announcementRequested,
                                 userInfo: [.announcement: status.message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    public func hide() {
        isExpanded = false
        panel.orderOut(nil)
        progress.stopAnimation(nil)
        showsProgress = false
        for view in [body, field, note] { view.layer?.removeAnimation(forKey: SearchSurface.revealKey) }
        dialog = nil
        field.stringValue = ""
        status = nil
        rows = []
        table.reloadData()
    }

    public func collapse() {
        let wasExpanded = isExpanded
        isExpanded = false
        field.stringValue = ""
        releaseKeyboard()
        if wasExpanded { onCollapse?() }
        layoutOverlay()
        if wasExpanded { SearchSurface.reveal(field) }
    }

    private func expand() {
        guard !isExpanded else { return }
        isExpanded = true
        onExpand?()
        layoutOverlay()
        SearchSurface.reveal(body)
    }

    private func focusSearchField() {
        guard dialog != nil else { return }
        panel.makeKey()
        panel.makeFirstResponder(field)
        expand()
    }

    @objc private func retrySearch() {
        focusSearchField()
        onRetry?()
    }

    @objc private func clearSearch() {
        field.stringValue = ""
        focusSearchField()
        onQueryChanged?("")
        layoutOverlay()
    }

    private func releaseKeyboard() {
        guard panel.isKeyWindow else { return }
        // Ordering a nonactivating panel out returns keyboard ownership to the original
        // application. Ordering it back in without making it key preserves the search bar.
        returningKeyboardToHost = true
        defer { returningKeyboardToHost = false }
        panel.makeFirstResponder(nil)
        panel.orderOut(nil)
        if dialog != nil { panel.orderFrontRegardless() }
    }

    private func layoutOverlay() {
        guard let dialog,
              let screen = NSScreen.screens.max(by: { lhs, rhs in
                  let a = lhs.frame.intersection(dialog.frame)
                  let b = rhs.frame.intersection(dialog.frame)
                  return a.width * a.height < b.width * b.height
              }) else { return }
        let placement = SearchOverlayPlacement(dialog: dialog.frame, screen: screen.visibleFrame)
        let width = placement.frame.width
        let showRetry = isExpanded && status?.canRetry == true
        let noteWidth = max(1, width - 53 - (showRetry ? 60 : 0))
        let noteHeight = configureNote(width: noteWidth, showRetry: showRetry)
        let rowsHeight = isExpanded ? min(300, rows.reduce(0) { $0 + $1.height }) : 0
        let footerHeight: CGFloat = rowsHeight > 0 && status == nil ? 27 : 0
        let frame = placement.fittingHeight(barHeight + rowsHeight + noteHeight + footerHeight).integral
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        let barY = placement.fieldAtTop ? frame.height - barHeight : 0
        searchGlyph.frame = CGRect(x: 10, y: barY + 9, width: 26, height: 26)
        clearQuery.isHidden = field.stringValue.isEmpty
        clearQuery.frame = CGRect(x: frame.width - 40, y: barY + 8, width: 28, height: 28)
        let fieldEnd = clearQuery.isHidden ? frame.width - 11 : clearQuery.frame.minX - 3
        field.frame = CGRect(x: 43, y: barY + 11, width: max(0, fieldEnd - 43), height: 21)
        let bodyY = placement.fieldAtTop ? 0 : barHeight
        body.frame = CGRect(x: 0, y: bodyY, width: frame.width, height: max(0, frame.height - barHeight))
        divider.isHidden = frame.height <= barHeight
        divider.frame = CGRect(x: 12, y: placement.fieldAtTop ? barY : barHeight,
                               width: max(0, frame.width - 24), height: 1)
        note.frame = CGRect(x: 38, y: 9, width: noteWidth, height: max(0, noteHeight - 18))
        noteIcon.frame = CGRect(x: 14, y: (noteHeight - 16) / 2, width: 16, height: 16)
        progress.frame = noteIcon.frame
        retry.frame = CGRect(x: frame.width - 59, y: (noteHeight - 22) / 2, width: 48, height: 22)
        footer.isHidden = footerHeight == 0
        footer.frame = CGRect(x: 0, y: 0, width: frame.width, height: footerHeight)
        scroll.frame = CGRect(x: 6, y: noteHeight + footerHeight, width: max(0, frame.width - 12),
                              height: max(0, frame.height - barHeight - noteHeight - footerHeight))
        scroll.isHidden = !isExpanded || rows.isEmpty
        updateFooter()
        table.sizeLastColumnToFit()
    }

    private func configureNote(width: CGFloat, showRetry: Bool) -> CGFloat {
        note.isHidden = status == nil
        retry.isHidden = !showRetry
        let showProgress = (status == .searching || status == .navigating)
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if showsProgress != showProgress {
            showsProgress = showProgress
            if showProgress { progress.startAnimation(nil) } else { progress.stopAnimation(nil) }
        }
        noteIcon.isHidden = note.isHidden || showProgress
        guard let status else { return 0 }
        note.stringValue = status.message
        note.toolTip = status.message
        let symbol: String
        switch status {
        case .prompt, .noResults: symbol = "magnifyingglass"
        case .searching: symbol = "ellipsis"
        case .navigating: symbol = "arrow.turn.down.right"
        case .finderUnavailable, .searchFailed, .navigationFailed: symbol = "exclamationmark.circle"
        }
        noteIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        noteIcon.contentTintColor = .secondaryLabelColor
        let textHeight = note.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: width, height: 1000)).height ?? 17
        return min(48, ceil(textHeight)) + 18
    }

    private func updateFooter() {
        guard !footer.isHidden, let dialog, let url = url(at: table.selectedRow) else { return }
        let action = url.hasDirectoryPath ? "前往文件夹" : (dialog.kind == .savePanel ? "前往所在文件夹" : "定位并选中")
        let title = "↩  \(action)"
        if footer.actionLabel.stringValue != title {
            footer.actionLabel.stringValue = title
            footer.needsLayout = true
        }
    }

    @objc private func accessibilityDisplayChanged() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for view in [body, field, note] { view.layer?.removeAnimation(forKey: SearchSurface.revealKey) }
            surface.layer?.removeAnimation(forKey: "Folderit.focus")
        }
        surface.needsDisplay = true
        table.needsDisplay = true
        layoutOverlay()
    }

    public func controlTextDidChange(_ obj: Notification) {
        expand()
        onQueryChanged?(field.stringValue)
    }

    public func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch command {
        case #selector(NSResponder.moveDown(_:)):
            moveSelection(by: 1)
        case #selector(NSResponder.moveUp(_:)):
            moveSelection(by: -1)
        case #selector(NSResponder.insertNewline(_:)):
            if table.selectedRow < 0, status?.canRetry == true {
                retrySearch()
            } else {
                select(row: table.selectedRow)
            }
        case #selector(NSResponder.cancelOperation(_:)):
            collapse()
        default: return false
        }
        return true
    }

    private func moveSelection(by delta: Int) {
        guard !rows.isEmpty else { return }
        var next = table.selectedRow + delta
        while rows.indices.contains(next) {
            if rows[next].url != nil {
                table.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
                table.scrollRowToVisible(next)
                return
            }
            next += delta
        }
    }

    private func url(at row: Int) -> URL? {
        rows.indices.contains(row) ? rows[row].url : nil
    }

    @objc private func clickResult() { select(row: table.clickedRow) }

    private func select(row: Int) {
        guard let url = url(at: row) else { return }
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        releaseKeyboard()
        onSelect?(url)
    }

    public func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    public func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { rows[row].height }

    public func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { url(at: row) != nil }

    public func tableViewSelectionDidChange(_ notification: Notification) { updateFooter() }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        SearchResultRow()
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case let .heading(title):
            return SearchSection(title: title)
        case let .item(url):
            let cell = SearchResultCell()
            cell.configure(url)
            cell.onPress = { [weak self] in
                guard let self, isExpanded, let index = rows.firstIndex(of: .item(url)) else { return }
                select(row: index)
            }
            return cell
        }
    }
}

private final class ClickSearchField: NSSearchField {
    var onPress: (() -> Void)?
    override var needsPanelToBecomeKey: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return true
    }
}

private final class ResultsTable: NSTableView {
    var onReturn: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            onReturn?()
        } else {
            super.keyDown(with: event)
        }
    }
}

private final class SearchGlyph: NSImageView {
    override func draw(_ dirtyRect: NSRect) {
        SearchSurface.tint.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 7, yRadius: 7).fill()
        super.draw(dirtyRect)
    }
}

private final class SearchSurface: NSView {
    static let revealKey = "Folderit.reveal"
    static let tint = NSColor(name: "FolderitSearchTint") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(srgbRed: 0.50, green: 0.84, blue: 0.77, alpha: 1)
            : NSColor(srgbRed: 0.086, green: 0.447, blue: 0.424, alpha: 1)
    }

    override func updateLayer() {
        super.updateLayer()
        layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        layer?.borderWidth = editing || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 1 : 0.5
        layer?.borderColor = (editing ? Self.tint : NSColor.separatorColor).cgColor
    }
    override var wantsUpdateLayer: Bool { true }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private var editing = false
    func setEditing(_ value: Bool) {
        guard editing != value else { return }
        let previous = layer?.presentation()?.borderColor ?? layer?.borderColor
        editing = value
        needsDisplay = true
        displayIfNeeded()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            layer?.removeAnimation(forKey: "Folderit.focus")
            return
        }
        let fade = CABasicAnimation(keyPath: "borderColor")
        fade.fromValue = previous
        fade.toValue = layer?.borderColor
        fade.duration = 0.12
        layer?.add(fade, forKey: "Folderit.focus")
    }

    // Only the presentation fades. The field and hit targets reach their final
    // positions synchronously, even if the user types or dismisses immediately.
    static func reveal(_ view: NSView) {
        guard let layer = view.layer else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            layer.removeAnimation(forKey: revealKey)
            return
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.animation(forKey: revealKey) != nil ? layer.presentation()?.opacity : 0.35
        fade.toValue = 1
        fade.duration = 0.14
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(fade, forKey: revealKey)
    }
}

private final class SearchSection: NSView {
    private let title: NSTextField
    init(title: String) {
        self.title = NSTextField(labelWithString: title)
        super.init(frame: .zero)
        self.title.font = .systemFont(ofSize: 11, weight: .semibold)
        self.title.textColor = .secondaryLabelColor
        addSubview(self.title)
    }
    required init?(coder: NSCoder) { nil }
    override func layout() {
        super.layout()
        title.frame = CGRect(x: 8, y: 4, width: max(0, bounds.width - 16), height: 17)
    }
}

private final class ShortcutFooter: NSView {
    let actionLabel = NSTextField(labelWithString: "")
    private let navigation = NSTextField(labelWithString: "↑↓  切换     Esc  收起")
    private let divider = NSBox()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        divider.boxType = .separator
        addSubview(divider)
        actionLabel.font = .systemFont(ofSize: 11, weight: .medium)
        navigation.font = .systemFont(ofSize: 11)
        for label in [actionLabel, navigation] {
            label.textColor = .secondaryLabelColor
            addSubview(label)
        }
        actionLabel.alignment = .right
    }
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        divider.frame = CGRect(x: 12, y: max(0, bounds.height - 1), width: max(0, bounds.width - 24), height: 1)
        let textWidth = min(actionLabel.intrinsicContentSize.width, max(0, bounds.width - 24))
        actionLabel.frame = CGRect(x: bounds.width - textWidth - 12, y: 5, width: textWidth, height: 16)
        let leadingWidth = max(0, actionLabel.frame.minX - 22)
        navigation.stringValue = leadingWidth >= 99 ? "↑↓  切换     Esc  收起" : "Esc  收起"
        navigation.frame = CGRect(x: 12, y: 5, width: leadingWidth, height: 16)
    }
}

private final class SearchResultRow: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override func drawSelection(in dirtyRect: NSRect) {
        let selection = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7)
        SearchSurface.tint.withAlphaComponent(0.14).setFill()
        selection.fill()
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            SearchSurface.tint.setStroke()
            selection.stroke()
        }
    }
}

private final class SearchPanel: NSPanel {
    var onMouseDown: ((CGPoint) -> Void)?
    var onEscape: (() -> Void)?
    var onKeyChanged: ((Bool) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func becomeKey() {
        super.becomeKey()
        onKeyChanged?(true)
    }
    override func resignKey() {
        super.resignKey()
        onKeyChanged?(false)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, (firstResponder as? NSTextView)?.hasMarkedText() != true {
            onEscape?()
            return
        }
        // Dispatch the click at the original geometry first. Opening a downward
        // list moves the window origin; forwarding the old local coordinates
        // after that resize would dispatch the same click to a result row.
        let click = event.type == .leftMouseDown ? convertPoint(toScreen: event.locationInWindow) : nil
        super.sendEvent(event)
        if let click { onMouseDown?(click) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           let editor = firstResponder as? NSTextView {
            switch event.charactersIgnoringModifiers {
            case "a": editor.selectAll(nil)
            case "x": editor.cut(nil)
            case "c": editor.copy(nil)
            case "v": editor.paste(nil)
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class SearchResultCell: NSTableCellView {
    var onPress: (() -> Void)?
    private let choose = NSButton(title: "", target: nil, action: nil)
    private let icon = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let path = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        name.font = .systemFont(ofSize: 13, weight: .medium)
        path.font = .systemFont(ofSize: 11)
        path.textColor = .secondaryLabelColor
        for label in [name, path] {
            label.lineBreakMode = .byTruncatingMiddle
            label.maximumNumberOfLines = 1
            addSubview(label)
        }
        icon.setAccessibilityHidden(true)
        addSubview(icon)
        choose.isTransparent = true
        choose.isBordered = false
        choose.refusesFirstResponder = true
        choose.target = self
        choose.action = #selector(chooseResult)
        addSubview(choose)
        setAccessibilityChildren(NSAccessibility.unignoredChildren(from: [choose]))
    }

    required init?(coder: NSCoder) { nil }

    @objc private func chooseResult() { onPress?() }

    func configure(_ url: URL) {
        name.stringValue = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        path.stringValue = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        icon.image = NSImage(systemSymbolName: url.hasDirectoryPath ? "folder.fill" : "doc.text", accessibilityDescription: nil)
        icon.contentTintColor = url.hasDirectoryPath ? SearchSurface.tint : .secondaryLabelColor
        toolTip = url.path
        choose.toolTip = url.path
        choose.setAccessibilityLabel(name.stringValue)
        choose.setAccessibilityHelp(url.path)
        setAccessibilityLabel("\(name.stringValue)，\(url.path)")
    }

    override func layout() {
        super.layout()
        choose.frame = bounds
        icon.frame = CGRect(x: 10, y: (bounds.height - 19) / 2, width: 19, height: 19)
        name.frame = CGRect(x: 38, y: bounds.midY, width: max(0, bounds.width - 48), height: 17)
        path.frame = CGRect(x: 38, y: bounds.midY - 16, width: max(0, bounds.width - 48), height: 15)
    }
}
