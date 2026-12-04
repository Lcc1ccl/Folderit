import AppKit
import FolderitDomain
import UniformTypeIdentifiers

/// A nonactivating panel takes keyboard focus only while the user edits the search field.
/// The owning application remains frontmost, including while a query is running.
@MainActor
public final class SearchOverlayController: NSObject, NSSearchFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    public var onExpand: (() -> Void)?
    public var onQueryChanged: ((String) -> Void)?
    public var onSelect: ((URL) -> Void)?
    public var onTogglePin: ((URL) -> Void)?
    public var onCollapse: (() -> Void)?
    public var onRetry: (() -> Void)?
    var onPreview: ((URL?) -> Void)?
    public private(set) var isExpanded = false
    public var isVisible: Bool { panel.isVisible }
    public var position: SearchOverlayPosition = .vertical {
        didSet {
            if position != oldValue { layoutOverlay() }
        }
    }

    var surfaceCornerRadiusForTesting: CGFloat { surface.currentCornerRadius }
    var isEchoVisibleForTesting: Bool { !echoPill.isHidden }
    var echoTextForTesting: String { echoPill.text }
    var usesGlassForTesting: Bool { surface.isGlassActive }
    var glassTransparencyForTesting: Double { surface.glassTransparency }
    var isShortcutHintVisibleForTesting: Bool { !optionTapBadge.isHidden }

    private let panel = SearchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                    backing: .buffered, defer: true)
    private let surface = SearchSurface()
    private let body = NSView()
    private let field = ClickSearchField()
    private let searchGlyph = NSImageView()
    private let echoPill = EchoPillView()
    private let optionTapBadge = KeycapBadgeView(text: "⌥⌥")
    private let clearQuery = NSButton()
    private let table = ResultsTable()
    private let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("Path"))
    private let scroll = NSScrollView()
    private let note = NSTextField(wrappingLabelWithString: "")
    private let noteIcon = NSImageView()
    private let progress = NSProgressIndicator()
    private let retry = NSButton(title: "", target: nil, action: nil)
    private let footer = ShortcutFooter()
    private let divider = HairlineView()
    private let barHeight: CGFloat = 44
    private var language = FolderitLanguage.current
    private var dialog: DialogContext?
    private var finderFrame: CGRect?
    private var finderSelection: URL?
    private var hoveredResult: URL?
    private var rows: [SearchRow] = []
    private var rowSections: [SearchSectionKind] = []
    private var displayedQuery = ""
    private var pinnedPaths = Set<String>()
    private var status: SearchOverlayStatus?
    private var showsProgress = false
    private var returningKeyboardToHost = false
    private var isOptionHeld = false
    private var echoResetTask: Task<Void, Never>?
    private var lastToggledPinPath: String?
    private var horizontalPlacement: OverlayHorizontalPlacement = .leading
    private var showsShortcutHint = true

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

        let container = surface.contentContainer
        panel.contentView = surface
        body.wantsLayer = true

        field.setAccessibilityIdentifier("Folderit.Search")
        field.delegate = self
        field.font = .systemFont(ofSize: 14)
        field.isBezeled = false
        field.drawsBackground = false
        if let cell = field.cell as? NSSearchFieldCell {
            cell.searchButtonCell = nil
            cell.cancelButtonCell = nil
        }
        searchGlyph.image = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: nil)
        searchGlyph.symbolConfiguration = .init(pointSize: 13, weight: .semibold)
        searchGlyph.contentTintColor = .secondaryLabelColor
        searchGlyph.setAccessibilityHidden(true)
        container.addSubview(searchGlyph)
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
            if key { clearAutoNavigationEcho() }
            updateSearchSurfaceChrome(isKey: key)
            if !key {
                setOptionHeld(false)
                if isExpanded, !returningKeyboardToHost { collapse() }
            }
        }
        panel.onOptionModifierChanged = { [weak self] held in
            self?.setOptionHeld(held)
        }
        panel.onOptionDigitShortcut = { [weak self] digit in
            self?.triggerOptionShortcut(digit) ?? false
        }
        field.wantsLayer = true
        container.addSubview(field)
        echoPill.isHidden = true
        container.addSubview(echoPill)
        container.addSubview(optionTapBadge)
        clearQuery.isBordered = false
        clearQuery.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)
        clearQuery.imagePosition = .imageOnly
        clearQuery.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        clearQuery.contentTintColor = .secondaryLabelColor
        clearQuery.setAccessibilityIdentifier("Folderit.ClearSearch")
        clearQuery.target = self
        clearQuery.action = #selector(clearSearch)
        container.addSubview(clearQuery)
        container.addSubview(body)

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
        container.addSubview(divider)
        body.addSubview(footer)
        surface.configure(expanded: false, accentTint: false)
        updateLanguage(language)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(accessibilityDisplayChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    public func show(dialog: DialogContext) {
        if self.dialog?.id != dialog.id {
            hide()
        }
        self.dialog = dialog
        updateSearchPlaceholder()
        layoutOverlay()
        if !panel.isVisible {
            panel.orderFrontRegardless()
            SearchSurface.reveal(field)
        }
    }

    public func applyStylePreferences(
        glassTransparency: Double = 0.65,
        horizontalPlacement: OverlayHorizontalPlacement = .leading,
        showsShortcutHint: Bool = true
    ) {
        self.horizontalPlacement = horizontalPlacement
        self.showsShortcutHint = showsShortcutHint
        surface.setGlassTransparency(glassTransparency)
        layoutOverlay()
    }

    public func showAutoNavigationEcho(for url: URL) {
        guard dialog != nil, !isExpanded, field.stringValue.isEmpty else { return }
        echoResetTask?.cancel()
        let folderName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        echoPill.text = language.text("search.echo", folderName)
        echoPill.isHidden = false
        field.isHidden = true
        updateSearchSurfaceChrome(isKey: panel.isKeyWindow)
        layoutOverlay()
        SearchSurface.reveal(echoPill)
        echoResetTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(1400)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.clearAutoNavigationEcho()
        }
    }

    public func toggleKeyboardFocus() {
        guard let dialog else { return }
        if !panel.isVisible {
            show(dialog: dialog)
        }
        if isExpanded || panel.isKeyWindow {
            collapse()
        } else {
            focusSearchField()
        }
    }

    /// Deliver the original event to the native field editor before releasing the Finder tap.
    func beginFinderSearch(frame: CGRect, firstKey: NSEvent) -> Bool {
        hide()
        guard let screen = screen(for: frame),
              SearchOverlayPlacement(finder: frame, screen: screen.visibleFrame) != nil else { return false }
        finderFrame = frame
        updateSearchPlaceholder()
        layoutOverlay()
        panel.orderFrontRegardless()
        focusSearchField()
        guard forwardFinderKey(firstKey) else {
            hide()
            return false
        }
        return true
    }

    func forwardFinderKey(_ event: NSEvent) -> Bool {
        guard finderFrame != nil, panel.isKeyWindow, let editor = field.currentEditor(),
              panel.firstResponder === editor else { return false }
        panel.sendEvent(event)
        return true
    }

    func moveFinderSearch(to frame: CGRect) -> Bool {
        guard finderFrame != nil, let screen = screen(for: frame),
              SearchOverlayPlacement(finder: frame, screen: screen.visibleFrame) != nil else { return false }
        finderFrame = frame
        layoutOverlay()
        return true
    }

    private func setPlaceholder(_ placeholder: String) {
        field.placeholderString = placeholder
        field.setAccessibilityLabel(placeholder)
    }

    package func updateLanguage(_ language: FolderitLanguage) {
        self.language = language
        updateSearchPlaceholder()
        field.setAccessibilityHelp(language.text("search.help"))
        let clearTitle = language.text("search.clear")
        clearQuery.toolTip = clearTitle
        clearQuery.setAccessibilityLabel(clearTitle)
        table.setAccessibilityLabel(language.text("search.locations"))
        if let column = table.tableColumns.first { column.title = language.text("search.location") }
        retry.title = language.text("search.retry")
        footer.updateShortcuts(in: language)
        let selection = table.selectedRowIndexes
        table.reloadData()
        table.selectRowIndexes(selection, byExtendingSelection: false)
        layoutOverlay()
    }

    private func updateSearchPlaceholder() {
        let title = language.text(dialog?.kind == .chooseDirectory ? "search.folders" : "search.filesOrFolders")
        field.placeholderString = title
        field.setAccessibilityLabel(title)
    }

    public func update(results: SearchOverlayResults, status: SearchOverlayStatus?) {
        let updated = results.rows
        let queryChanged = displayedQuery != results.query
        displayedQuery = results.query
        pinnedPaths = Set(results.pinned.map { $0.standardizedFileURL.path })
        var firstNewResult: Int?
        if rows != updated || queryChanged {
            let selected = finderFrame == nil
                ? (queryChanged ? nil : url(at: table.selectedRow))
                : finderSelection ?? (queryChanged ? nil : url(at: table.selectedRow))
            if let hoveredResult, !updated.contains(.item(hoveredResult)) {
                self.hoveredResult = nil
                onPreview?(nil)
            }
            rows = updated
            rowSections = computeSectionKinds(for: updated)
            table.reloadData()
            let preserved = selected.flatMap { selected in
                rows.firstIndex { $0.url?.standardizedFileURL.path == selected.standardizedFileURL.path }
            }
            let match = results.query.isEmpty ? nil : results.firstMatch
            let next = preserved ?? match.flatMap { rows.firstIndex(of: .item($0)) }
            if let next {
                table.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
                if preserved == nil { firstNewResult = next }
            } else {
                table.deselectAll(nil)
            }
            table.updateSelectionPill(forRow: table.selectedRow, animated: false)
        }
        let statusChanged = self.status != status
        self.status = status
        layoutOverlay()
        if isExpanded, let firstNewResult { table.scrollRowToVisible(firstNewResult) }
        if statusChanged, case .searchFailed = status { SearchSurface.reveal(note) }
        if statusChanged, case .navigationFailed = status { SearchSurface.reveal(note) }
        if statusChanged, panel.isKeyWindow, let status, status != .searching, status != .navigating {
            NSAccessibility.post(element: panel, notification: .announcementRequested,
                                 userInfo: [.announcement: status.message(in: language),
                                            .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    public func hide() {
        clearAutoNavigationEcho()
        setOptionHeld(false)
        lastToggledPinPath = nil
        isExpanded = false
        panel.orderOut(nil)
        progress.stopAnimation(nil)
        showsProgress = false
        for view in [body, field, note, echoPill] {
            view.layer?.removeAnimation(forKey: SearchSurface.revealKey)
            view.layer?.removeAnimation(forKey: SearchSurface.drawerRevealKey)
        }
        dialog = nil
        finderFrame = nil
        finderSelection = nil
        hoveredResult = nil
        field.stringValue = ""
        status = nil
        rows = []
        rowSections = []
        displayedQuery = ""
        pinnedPaths = []
        table.reloadData()
        table.updateSelectionPill(forRow: -1, animated: false)
        surface.configure(expanded: false, accentTint: false)
    }

    public func collapse() {
        if finderFrame != nil {
            onCollapse?()
            return
        }
        let wasExpanded = isExpanded
        clearAutoNavigationEcho()
        setOptionHeld(false)
        isExpanded = false
        field.stringValue = ""
        table.deselectAll(nil)
        table.updateSelectionPill(forRow: -1, animated: false)
        releaseKeyboard()
        if wasExpanded { onCollapse?() }
        layoutOverlay()
        if wasExpanded { SearchSurface.reveal(field) }
    }

    private func expand() {
        clearAutoNavigationEcho()
        guard !isExpanded else { return }
        isExpanded = true
        onExpand?()
        let anchorAtTop = layoutOverlay()
        SearchSurface.revealDrawer(body, anchorAtTop: anchorAtTop)
    }

    private func focusSearchField() {
        guard dialog != nil || finderFrame != nil else { return }
        clearAutoNavigationEcho()
        panel.makeKey()
        panel.makeFirstResponder(field)
        expand()
    }

    private func clearAutoNavigationEcho() {
        echoResetTask?.cancel()
        echoResetTask = nil
        let wasVisible = !echoPill.isHidden
        echoPill.isHidden = true
        field.isHidden = false
        updateSearchSurfaceChrome(isKey: panel.isKeyWindow)
        if wasVisible {
            layoutOverlay()
            SearchSurface.reveal(field)
        }
    }

    private func updateSearchSurfaceChrome(isKey: Bool) {
        let echoActive = !echoPill.isHidden
        searchGlyph.contentTintColor = (isKey || echoActive) ? FolderitPalette.accent : .secondaryLabelColor
        surface.configure(expanded: isExpanded, accentTint: isKey || echoActive)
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

    private func screen(for anchor: CGRect) -> NSScreen? {
        NSScreen.screens.max { lhs, rhs in
            let a = lhs.frame.intersection(anchor)
            let b = rhs.frame.intersection(anchor)
            return a.width * a.height < b.width * b.height
        }
    }

    @discardableResult
    private func layoutOverlay() -> Bool {
        guard let anchor = finderFrame ?? dialog?.frame, let screen = screen(for: anchor) else { return true }
        let placement: SearchOverlayPlacement
        if finderFrame != nil {
            guard let inside = SearchOverlayPlacement(finder: anchor, screen: screen.visibleFrame) else { return true }
            placement = inside
        } else {
            placement = SearchOverlayPlacement(dialog: anchor, screen: screen.visibleFrame,
                                               position: position, horizontalPlacement: horizontalPlacement)
        }
        let width = placement.frame.width
        let showRetry = isExpanded && status?.canRetry == true
        let retryWidth = max(48, ceil(retry.intrinsicContentSize.width))
        let noteWidth = max(1, width - 53 - (showRetry ? retryWidth + 12 : 0))
        let noteHeight = configureNote(width: noteWidth, showRetry: showRetry)
        let rowsHeight = isExpanded ? min(300, rows.reduce(0) { $0 + $1.height }) : 0
        let footerHeight: CGFloat = rowsHeight > 0 && status == nil ? 29 : 0
        let frame = placement.fittingHeight(barHeight + rowsHeight + noteHeight + footerHeight).integral
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        surface.configure(expanded: isExpanded, accentTint: panel.isKeyWindow || !echoPill.isHidden)

        let barY = placement.fieldAtTop ? frame.height - barHeight : 0
        searchGlyph.frame = CGRect(x: 10, y: barY + 9, width: 26, height: 26)
        clearQuery.isHidden = field.stringValue.isEmpty
        clearQuery.frame = CGRect(x: frame.width - 40, y: barY + 8, width: 28, height: 28)

        let showOptionBadge = showsShortcutHint && !isExpanded && field.stringValue.isEmpty && echoPill.isHidden
        optionTapBadge.isHidden = !showOptionBadge
        let badgeSize = optionTapBadge.fittingBadgeSize
        optionTapBadge.frame = CGRect(
            x: frame.width - badgeSize.width - 12,
            y: barY + (barHeight - badgeSize.height) / 2,
            width: badgeSize.width,
            height: badgeSize.height
        )

        let trailingEnd: CGFloat =
            if !clearQuery.isHidden { clearQuery.frame.minX - 3 }
            else if showOptionBadge { optionTapBadge.frame.minX - 6 }
            else { frame.width - 11 }

        field.frame = CGRect(x: 43, y: barY + 11, width: max(0, trailingEnd - 43), height: 21)
        echoPill.frame = CGRect(x: 41, y: barY + 9, width: max(0, frame.width - 53), height: 26)

        let bodyY = placement.fieldAtTop ? 0 : barHeight
        body.frame = CGRect(x: 0, y: bodyY, width: frame.width, height: max(0, frame.height - barHeight))
        divider.isHidden = frame.height <= barHeight
        divider.frame = CGRect(x: 14, y: placement.fieldAtTop ? barY : barHeight,
                               width: max(0, frame.width - 28), height: 1)
        note.frame = CGRect(x: 38, y: 9, width: noteWidth, height: max(0, noteHeight - 18))
        noteIcon.frame = CGRect(x: 14, y: (noteHeight - 16) / 2, width: 16, height: 16)
        progress.frame = noteIcon.frame
        retry.frame = CGRect(x: frame.width - 11 - retryWidth, y: (noteHeight - 22) / 2, width: retryWidth, height: 22)
        footer.isHidden = footerHeight == 0
        footer.frame = CGRect(x: 0, y: 0, width: frame.width, height: footerHeight)
        scroll.frame = CGRect(x: 8, y: noteHeight + footerHeight, width: max(0, frame.width - 16),
                              height: max(0, frame.height - barHeight - noteHeight - footerHeight))
        scroll.isHidden = !isExpanded || rows.isEmpty
        updateFooter()
        table.sizeLastColumnToFit()
        table.updateSelectionPill(forRow: table.selectedRow, animated: false)
        return placement.fieldAtTop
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
        let message = status.message(in: language)
        note.stringValue = message
        note.toolTip = message
        let symbol: String
        switch status {
        case .prompt, .noResults: symbol = "magnifyingglass"
        case .searching: symbol = "ellipsis"
        case .navigating: symbol = "arrow.turn.down.right"
        case .finderUnavailable, .searchFailed, .navigationFailed, .recentsUnavailable, .finderSearchStatus:
            symbol = "exclamationmark.circle"
        }
        noteIcon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        noteIcon.contentTintColor = .secondaryLabelColor
        let textHeight = note.cell?.cellSize(forBounds: CGRect(x: 0, y: 0, width: width, height: 1000)).height ?? 17
        return min(48, ceil(textHeight)) + 18
    }

    private func updateFooter() {
        guard !footer.isHidden else { return }
        let title: String
        if let url = url(at: table.selectedRow) {
            title = if finderFrame != nil {
                language.text("search.finderSelect")
            } else if url.hasDirectoryPath {
                language.text("search.goToFolder")
            } else {
                language.text(dialog?.kind == .savePanel ? "search.goToEnclosingFolder" : "search.revealAndSelect")
            }
        } else {
            title = ""
        }
        footer.updateAction(title)
    }

    private func computeSectionKinds(for rows: [SearchRow]) -> [SearchSectionKind] {
        var current = SearchSectionKind.recentOrHits
        return rows.map { row in
            if case let .heading(title) = row {
                switch title {
                case .pinned: current = .pinned
                case .finder: current = .finder
                default: current = .recentOrHits
                }
            }
            return current
        }
    }

    private func setOptionHeld(_ held: Bool) {
        let effective = held && isExpanded
        guard isOptionHeld != effective else { return }
        isOptionHeld = effective
        table.enumerateAvailableRowViews { [self] rowView, index in
            guard let cell = rowView.view(atColumn: 0) as? SearchResultCell else { return }
            cell.setShortcutBadge(optionShortcutLabel(forRow: index))
        }
    }

    private func optionShortcutLabel(forRow row: Int) -> String? {
        guard isOptionHeld, let digit = optionDigit(forRow: row) else { return nil }
        return "⌥\(digit)"
    }

    private func optionDigit(forRow targetRow: Int) -> Int? {
        guard rows.indices.contains(targetRow), rows[targetRow].url != nil else { return nil }
        var count = 0
        for idx in 0...targetRow {
            if rows[idx].url != nil {
                count += 1
            }
        }
        return (1...4).contains(count) ? count : nil
    }

    private func selectableRowIndex(forOneBasedNumber digit: Int) -> Int? {
        guard (1...4).contains(digit) else { return nil }
        var count = 0
        for (idx, row) in rows.enumerated() where row.url != nil {
            count += 1
            if count == digit { return idx }
        }
        return nil
    }

    private func triggerOptionShortcut(_ digit: Int) -> Bool {
        guard isExpanded, let rowIndex = selectableRowIndex(forOneBasedNumber: digit) else { return false }
        select(row: rowIndex)
        return true
    }

    @objc private func accessibilityDisplayChanged() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for view in [body, field, note, echoPill] {
                view.layer?.removeAnimation(forKey: SearchSurface.revealKey)
                view.layer?.removeAnimation(forKey: SearchSurface.drawerRevealKey)
            }
        }
        surface.refreshAppearance()
        divider.needsDisplay = true
        footer.refreshAppearance()
        table.refreshAppearance()
        table.enumerateAvailableRowViews { row, _ in row.needsDisplay = true }
        layoutOverlay()
    }

    public func controlTextDidChange(_ obj: Notification) {
        expand()
        if finderFrame != nil, (field.currentEditor() as? NSTextView)?.hasMarkedText() == true { return }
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
        let start = table.selectedRow < 0 && delta < 0 ? rows.count : table.selectedRow
        var next = start + delta
        while rows.indices.contains(next) {
            if let url = rows[next].url {
                table.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
                table.scrollRowToVisible(next)
                if finderFrame != nil {
                    hoveredResult = nil
                    finderSelection = url
                    onPreview?(url)
                }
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
        if finderFrame == nil { releaseKeyboard() }
        onSelect?(url)
    }

    public func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    public func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { rows[row].height }

    public func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { url(at: row) != nil }

    public func tableViewSelectionDidChange(_ notification: Notification) {
        table.enumerateAvailableRowViews { [self] row, index in
            guard let url = url(at: index), let cell = row.view(atColumn: 0) as? SearchResultCell else { return }
            cell.updateSelection(table.isRowSelected(index), for: url)
        }
        table.updateSelectionPill(forRow: table.selectedRow, animated: true)
        updateFooter()
    }

    public func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        SearchResultRow()
    }

    public func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case let .heading(section):
            return SearchSection(title: language.text(section.rawValue))
        case let .item(url):
            let sectionKind = rowSections.indices.contains(row) ? rowSections[row] : .recentOrHits
            let cell = SearchResultCell()
            let standardizedPath = url.standardizedFileURL.path
            let isPinned = pinnedPaths.contains(standardizedPath)
            cell.configure(url, pinned: isPinned, allowsPin: finderFrame == nil, sectionKind: sectionKind,
                           query: displayedQuery, shortcutBadge: optionShortcutLabel(forRow: row), language: language)
            cell.updateSelection(tableView.isRowSelected(row), for: url)
            if lastToggledPinPath == standardizedPath {
                lastToggledPinPath = nil
                cell.animatePinFeedback()
            }
            if finderFrame != nil {
                cell.onHover = { [weak self] entered in
                    guard let self, finderFrame != nil, let index = rows.firstIndex(of: .item(url)) else { return }
                    if entered {
                        hoveredResult = url
                        finderSelection = url
                        table.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
                        onPreview?(url)
                    } else if hoveredResult == url {
                        hoveredResult = nil
                        onPreview?(nil)
                    }
                }
            }
            cell.onPress = { [weak self] in
                guard let self, isExpanded, let index = rows.firstIndex(of: .item(url)) else { return }
                select(row: index)
            }
            cell.onTogglePin = { [weak self] in
                self?.lastToggledPinPath = standardizedPath
                self?.onTogglePin?(url)
            }
            return cell
        }
    }
}

private enum SearchSectionKind {
    case pinned
    case finder
    case recentOrHits
}

@MainActor
private enum FileTypeIconCache {
    private static let cache = NSCache<NSString, NSImage>()

    static func icon(for url: URL) -> NSImage {
        let ext = url.pathExtension.lowercased()
        let key = (ext.isEmpty ? url.path : "ext:\(ext)") as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let image: NSImage
        if FileManager.default.fileExists(atPath: url.path) {
            image = NSWorkspace.shared.icon(forFile: url.path)
        } else if !ext.isEmpty, let utType = UTType(filenameExtension: ext) {
            image = NSWorkspace.shared.icon(for: utType)
        } else {
            image = NSWorkspace.shared.icon(for: .data)
        }
        let copy = (image.copy() as? NSImage) ?? image
        copy.size = NSSize(width: 19, height: 19)
        copy.isTemplate = false
        cache.setObject(copy, forKey: key)
        return copy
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
    private let selectionPillLayer = CALayer()
    private let selectionRimLayer = CALayer()
    private var previousSelectedRow = -1

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        selectionPillLayer.zPosition = -10
        selectionPillLayer.cornerRadius = 12
        selectionPillLayer.cornerCurve = .continuous
        selectionPillLayer.opacity = 0
        selectionRimLayer.cornerRadius = 12
        selectionRimLayer.cornerCurve = .continuous
        selectionRimLayer.borderWidth = 1
        selectionPillLayer.addSublayer(selectionRimLayer)
        layer?.addSublayer(selectionPillLayer)
        refreshAppearance()
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    func refreshAppearance() {
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        selectionPillLayer.backgroundColor = FolderitPalette.accent.withAlphaComponent(highContrast ? 0.22 : 0.16).cgColor
        selectionPillLayer.borderWidth = highContrast ? 1 : 0
        selectionPillLayer.borderColor = (highContrast ? FolderitPalette.accentText : FolderitPalette.accent).cgColor
        let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        selectionRimLayer.isHidden = highContrast
        selectionRimLayer.borderColor = NSColor.white.withAlphaComponent(dark ? 0.14 : 0.45).cgColor
    }

    func updateSelectionPill(forRow row: Int, animated: Bool) {
        guard row >= 0, row < numberOfRows else {
            previousSelectedRow = -1
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            selectionPillLayer.opacity = 0
            CATransaction.commit()
            return
        }
        let targetFrame = rect(ofRow: row).insetBy(dx: 0, dy: 1)
        let shouldSlide = animated
            && previousSelectedRow >= 0
            && selectionPillLayer.opacity > 0.1
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        previousSelectedRow = row

        CATransaction.begin()
        if shouldSlide {
            CATransaction.setAnimationDuration(0.14)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1))
        } else {
            CATransaction.setDisableActions(true)
        }
        selectionPillLayer.frame = targetFrame
        selectionRimLayer.frame = CGRect(origin: .zero, size: targetFrame.size)
        selectionPillLayer.opacity = 1
        CATransaction.commit()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 36 || event.keyCode == 76 {
            onReturn?()
        } else {
            super.keyDown(with: event)
        }
    }
}

private final class SearchSurface: NSView {
    static let revealKey = "Folderit.reveal"
    static let drawerRevealKey = "Folderit.drawerReveal"

    let contentContainer = NSView()
    private let fallbackFill = NSView()
    private let frostVeilView = FrostVeilView()
    private var glassEffectView: NSView?
    private(set) var currentCornerRadius: CGFloat = 22
    private(set) var glassTransparency: Double = 0.65
    private var accentTintActive = false

    var isGlassActive: Bool {
        glassEffectView != nil
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            && glassTransparency > 0.02
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerCurve = .continuous
        fallbackFill.wantsLayer = true
        fallbackFill.layer?.cornerCurve = .continuous
        addSubview(fallbackFill)

        frostVeilView.wantsLayer = true
        frostVeilView.layer?.cornerCurve = .continuous
        frostVeilView.isHidden = true
        contentContainer.addSubview(frostVeilView, positioned: .below, relativeTo: nil)

        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.style = .regular
            glass.cornerRadius = currentCornerRadius
            // Xcode 26 can build this view; the interactive setter is available at runtime on macOS 27.
            if #available(macOS 27.0, *), glass.responds(to: NSSelectorFromString("setEffectIsInteractive:")) {
                glass.setValue(true, forKey: "effectIsInteractive")
            }
            addSubview(glass)
            self.glassEffectView = glass
        }

        syncContainerPlacement()
        refreshAppearance()
    }

    required init?(coder: NSCoder) { nil }

    func setGlassTransparency(_ transparency: Double) {
        let clamped = min(max(transparency, 0.0), 1.0)
        guard abs(glassTransparency - clamped) > 0.001 else { return }
        glassTransparency = clamped
        refreshAppearance()
    }

    func configure(expanded: Bool, accentTint: Bool) {
        let radius: CGFloat = expanded ? 20 : 22
        let radiusChanged = currentCornerRadius != radius
        currentCornerRadius = radius
        accentTintActive = accentTint
        layer?.cornerRadius = radius
        fallbackFill.layer?.cornerRadius = radius
        frostVeilView.layer?.cornerRadius = radius

        if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
            let applyProperties = {
                glass.cornerRadius = radius
                glass.tintColor = accentTint ? FolderitPalette.accent.withAlphaComponent(0.05) : nil
            }
            if radiusChanged && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.18
                    context.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
                    applyProperties()
                }
            } else {
                applyProperties()
            }
        }
        refreshAppearance()
    }

    func refreshAppearance() {
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        syncContainerPlacement()

        if isGlassActive {
            if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
                glass.style = glassTransparency >= 0.78 ? .clear : .regular
            }
            if glassTransparency < 0.65 {
                let veilAlpha = CGFloat((0.65 - glassTransparency) / 0.65) * 0.78
                frostVeilView.isHidden = false
                frostVeilView.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(veilAlpha).cgColor
            } else {
                frostVeilView.isHidden = true
                frostVeilView.layer?.backgroundColor = nil
            }
        } else {
            frostVeilView.isHidden = true
            frostVeilView.layer?.backgroundColor = nil
        }

        fallbackFill.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        fallbackFill.layer?.borderWidth = highContrast ? 1 : (reduceTransparency || glassTransparency <= 0.02 ? 0.5 : 0)
        fallbackFill.layer?.borderColor = NSColor.separatorColor.cgColor
        needsLayout = true
    }

    private func syncContainerPlacement() {
        let useGlass = isGlassActive
        fallbackFill.isHidden = useGlass
        if #available(macOS 26.0, *), let glass = glassEffectView as? NSGlassEffectView {
            glass.isHidden = !useGlass
            if useGlass {
                if glass.contentView !== contentContainer {
                    glass.contentView = contentContainer
                }
            } else {
                if glass.contentView === contentContainer {
                    glass.contentView = nil
                }
                if contentContainer.superview !== self {
                    addSubview(contentContainer)
                }
            }
        } else if contentContainer.superview !== self {
            addSubview(contentContainer)
        }
    }

    override func layout() {
        super.layout()
        fallbackFill.frame = bounds
        glassEffectView?.frame = bounds
        contentContainer.frame = bounds
        frostVeilView.frame = contentContainer.bounds
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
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

    static func revealDrawer(_ view: NSView, anchorAtTop: Bool) {
        guard let layer = view.layer else { return }
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            layer.removeAnimation(forKey: drawerRevealKey)
            return
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0.25
        fade.toValue = 1
        fade.duration = 0.16
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)

        let slide = CASpringAnimation(keyPath: "transform.translation.y")
        slide.fromValue = anchorAtTop ? 6.0 : -6.0
        slide.toValue = 0.0
        slide.mass = 1.0
        slide.stiffness = 380
        slide.damping = 30
        slide.duration = slide.settlingDuration

        let group = CAAnimationGroup()
        group.animations = [fade, slide]
        group.duration = max(fade.duration, slide.settlingDuration)
        layer.add(group, forKey: drawerRevealKey)
    }
}

private final class FrostVeilView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class HairlineView: NSView {
    override var wantsUpdateLayer: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
    override func updateLayer() {
        super.updateLayer()
        let alpha: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast ? 0.9 : 0.22
        layer?.backgroundColor = NSColor.separatorColor.withAlphaComponent(alpha).cgColor
    }
}

private final class EchoPillView: NSView {
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            needsLayout = true
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 13
        layer?.cornerCurve = .continuous
        iconView.image = NSImage(systemSymbolName: "arrow.turn.down.right", accessibilityDescription: nil)
        iconView.symbolConfiguration = .init(pointSize: 11, weight: .semibold)
        iconView.contentTintColor = FolderitPalette.accentText
        iconView.setAccessibilityHidden(true)
        addSubview(iconView)

        label.font = .systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = FolderitPalette.accentText
        label.lineBreakMode = .byTruncatingMiddle
        addSubview(label)
        refreshColors()
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshColors()
    }

    private func refreshColors() {
        layer?.backgroundColor = FolderitPalette.accent.withAlphaComponent(0.14).cgColor
    }

    override func layout() {
        super.layout()
        iconView.frame = CGRect(x: 9, y: (bounds.height - 13) / 2, width: 13, height: 13)
        label.frame = CGRect(x: 26, y: (bounds.height - 17) / 2, width: max(0, bounds.width - 36), height: 17)
    }
}

private final class KeycapBadgeView: NSView {
    private let label = NSTextField(labelWithString: "")
    private var highlighted: Bool

    var text: String {
        get { label.stringValue }
        set {
            label.stringValue = newValue
            needsLayout = true
        }
    }

    var fittingBadgeSize: CGSize {
        let textWidth = ceil(label.intrinsicContentSize.width)
        return CGSize(width: max(20, textWidth + 10), height: 18)
    }

    init(text: String, highlighted: Bool = false) {
        self.highlighted = highlighted
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
        label.stringValue = text
        label.alignment = .center
        label.font = .monospacedSystemFont(ofSize: 10.5, weight: .semibold)
        addSubview(label)
        refreshAppearance()
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshAppearance()
    }

    func refreshAppearance() {
        if highlighted {
            let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            layer?.backgroundColor = (highContrast ? FolderitPalette.accentText : FolderitPalette.accent).cgColor
            layer?.borderColor = NSColor.clear.cgColor
            label.textColor = FolderitPalette.onAccent
        } else {
            let dark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(dark ? 0.14 : 0.07).cgColor
            layer?.borderColor = NSColor.labelColor.withAlphaComponent(dark ? 0.22 : 0.14).cgColor
            label.textColor = .secondaryLabelColor
        }
    }

    override func layout() {
        super.layout()
        let textHeight = ceil(label.intrinsicContentSize.height)
        label.frame = CGRect(x: 4, y: (bounds.height - textHeight) / 2, width: max(0, bounds.width - 8), height: textHeight)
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
    private let moveCap = KeycapBadgeView(text: "↑↓")
    private let moveText = NSTextField(labelWithString: "切换")
    private let escCap = KeycapBadgeView(text: "Esc")
    private let escText = NSTextField(labelWithString: "收起")
    private let returnCap = KeycapBadgeView(text: "↩")
    private let actionText = NSTextField(labelWithString: "")
    private let divider = HairlineView()
    private var currentActionTitle = ""

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addSubview(divider)
        for label in [moveText, escText, actionText] {
            label.font = .systemFont(ofSize: 11, weight: label === actionText ? .medium : .regular)
            label.textColor = .secondaryLabelColor
            addSubview(label)
        }
        for cap in [moveCap, escCap, returnCap] {
            addSubview(cap)
        }
    }

    required init?(coder: NSCoder) { nil }

    func updateShortcuts(in language: FolderitLanguage) {
        moveText.stringValue = language.text("search.shortcutMove")
        escText.stringValue = language.text("search.shortcutCollapse")
        needsLayout = true
    }

    func updateAction(_ title: String) {
        guard currentActionTitle != title else { return }
        currentActionTitle = title
        actionText.stringValue = title
        returnCap.isHidden = title.isEmpty
        actionText.isHidden = title.isEmpty
        needsLayout = true
    }

    func refreshAppearance() {
        divider.needsDisplay = true
        for cap in [moveCap, escCap, returnCap] {
            cap.refreshAppearance()
        }
    }

    override func layout() {
        super.layout()
        divider.frame = CGRect(x: 12, y: max(0, bounds.height - 1), width: max(0, bounds.width - 24), height: 1)
        let centerY = (bounds.height - 1) / 2

        var rightCursor = bounds.width - 12
        if !currentActionTitle.isEmpty {
            let actionWidth = min(ceil(actionText.intrinsicContentSize.width), max(0, bounds.width - 120))
            let actionHeight = ceil(actionText.intrinsicContentSize.height)
            actionText.frame = CGRect(x: rightCursor - actionWidth, y: centerY - actionHeight / 2, width: actionWidth, height: actionHeight)
            let capSize = returnCap.fittingBadgeSize
            returnCap.frame = CGRect(x: actionText.frame.minX - capSize.width - 4, y: centerY - capSize.height / 2, width: capSize.width, height: capSize.height)
            rightCursor = returnCap.frame.minX - 10
        }

        var leftCursor: CGFloat = 12
        let moveCapSize = moveCap.fittingBadgeSize
        let moveTextWidth = ceil(moveText.intrinsicContentSize.width)
        let escCapSize = escCap.fittingBadgeSize
        let escTextWidth = ceil(escText.intrinsicContentSize.width)
        let showMove = leftCursor + moveCapSize.width + 4 + moveTextWidth + 10 + escCapSize.width + 4 + escTextWidth <= rightCursor

        moveCap.isHidden = !showMove
        moveText.isHidden = !showMove
        if showMove {
            let moveHeight = ceil(moveText.intrinsicContentSize.height)
            moveCap.frame = CGRect(x: leftCursor, y: centerY - moveCapSize.height / 2, width: moveCapSize.width, height: moveCapSize.height)
            moveText.frame = CGRect(x: moveCap.frame.maxX + 4, y: centerY - moveHeight / 2, width: moveTextWidth, height: moveHeight)
            leftCursor = moveText.frame.maxX + 10
        }

        let escHeight = ceil(escText.intrinsicContentSize.height)
        escCap.frame = CGRect(x: leftCursor, y: centerY - escCapSize.height / 2, width: escCapSize.width, height: escCapSize.height)
        escText.frame = CGRect(x: escCap.frame.maxX + 4, y: centerY - escHeight / 2, width: max(0, min(escTextWidth, rightCursor - escCap.frame.maxX - 4)), height: escHeight)
    }
}

private final class SearchResultRow: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    override func drawSelection(in dirtyRect: NSRect) {}
}

private final class SearchPanel: NSPanel {
    var onMouseDown: ((CGPoint) -> Void)?
    var onEscape: (() -> Void)?
    var onKeyChanged: ((Bool) -> Void)?
    var onOptionModifierChanged: ((Bool) -> Void)?
    var onOptionDigitShortcut: ((Int) -> Bool)?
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
        if event.type == .flagsChanged {
            let mods = event.modifierFlags.intersection([.option, .command, .control, .shift])
            onOptionModifierChanged?(mods == .option)
        }
        if event.type == .keyDown, (firstResponder as? NSTextView)?.hasMarkedText() != true {
            if event.keyCode == 53 {
                onEscape?()
                return
            }
            let mods = event.modifierFlags.intersection([.option, .command, .control, .shift])
            if mods == .option, let digit = Self.digit(forKeyCode: event.keyCode), onOptionDigitShortcut?(digit) == true {
                return
            }
        }
        // Dispatch the click at the original geometry first. Opening a downward
        // list moves the window origin; forwarding the old local coordinates
        // after that resize would dispatch the same click to a result row.
        let click = event.type == .leftMouseDown ? convertPoint(toScreen: event.locationInWindow) : nil
        super.sendEvent(event)
        if let click { onMouseDown?(click) }
    }

    private static func digit(forKeyCode keyCode: UInt16) -> Int? {
        switch keyCode {
        case 18, 83: 1
        case 19, 84: 2
        case 20, 85: 3
        case 21, 86: 4
        default: nil
        }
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
    var onTogglePin: (() -> Void)?
    var onHover: ((Bool) -> Void)?
    private let choose = NSButton(title: "", target: nil, action: nil)
    private let pin = NSButton()
    private let shortcutBadge = KeycapBadgeView(text: "", highlighted: true)
    private let icon = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let path = NSTextField(labelWithString: "")
    private var isDirectory = false
    private var sectionKind: SearchSectionKind = .recentOrHits
    private var allowsPin = true
    private var isPinned = false
    private var isHovered = false
    private var isSelected = false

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
        pin.wantsLayer = true
        pin.isBordered = false
        pin.imagePosition = .imageOnly
        pin.refusesFirstResponder = true
        pin.target = self
        pin.action = #selector(togglePin)
        pin.setAccessibilityIdentifier("Folderit.PinDirectory")
        addSubview(pin)
        shortcutBadge.isHidden = true
        addSubview(shortcutBadge)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { nil }

    @objc private func chooseResult() { onPress?() }
    @objc private func togglePin() { onTogglePin?() }

    func configure(_ url: URL, pinned: Bool, allowsPin: Bool, sectionKind: SearchSectionKind, query: String,
                   shortcutBadge badgeText: String?, language: FolderitLanguage) {
        isDirectory = url.hasDirectoryPath
        self.sectionKind = sectionKind
        self.allowsPin = allowsPin
        isPinned = pinned
        let displayName = url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent
        setHighlightedName(displayName, query: query)
        path.stringValue = (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        if isDirectory {
            icon.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)
            icon.contentTintColor = directoryIconColor(selected: isSelected)
        } else {
            icon.image = FileTypeIconCache.icon(for: url)
            icon.contentTintColor = nil
        }
        toolTip = url.path
        choose.toolTip = url.path
        choose.setAccessibilityLabel(displayName)
        choose.setAccessibilityHelp(url.path)
        if isDirectory && allowsPin {
            let action = language.text(pinned ? "search.unpin" : "search.pin")
            pin.image = NSImage(systemSymbolName: pinned ? "pin.fill" : "pin", accessibilityDescription: nil)
            pin.contentTintColor = pinned ? FolderitPalette.accent : .secondaryLabelColor
            pin.toolTip = action
            pin.setAccessibilityLabel(language.text(pinned ? "search.unpinFolder" : "search.pinFolder", displayName))
            pin.setAccessibilityHelp(url.path)
            choose.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: action) { [weak self] in
                guard let self, let onTogglePin else { return false }
                onTogglePin()
                return true
            }])
        }
        setShortcutBadge(badgeText)
        updatePinVisibility()
        setAccessibilityLabel(language.text("search.resultAccessibility", displayName, url.path))
    }

    func updateSelection(_ selected: Bool, for url: URL) {
        isSelected = selected
        needsDisplay = true
        if url.hasDirectoryPath {
            icon.contentTintColor = directoryIconColor(selected: selected)
        }
        choose.setAccessibilitySelected(selected)
        setAccessibilitySelected(selected)
    }

    func setShortcutBadge(_ text: String?) {
        if let text, !text.isEmpty {
            shortcutBadge.text = text
            shortcutBadge.isHidden = false
        } else {
            shortcutBadge.isHidden = true
        }
        needsLayout = true
    }

    func animatePinFeedback() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, let layer = pin.layer else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .default)
        let oldAnchor = layer.anchorPoint
        let newAnchor = CGPoint(x: 0.5, y: 0.5)
        if oldAnchor != newAnchor {
            let boundsSize = layer.bounds.size
            layer.anchorPoint = newAnchor
            layer.position = CGPoint(
                x: layer.position.x + (newAnchor.x - oldAnchor.x) * boundsSize.width,
                y: layer.position.y + (newAnchor.y - oldAnchor.y) * boundsSize.height
            )
        }
        let bounce = CASpringAnimation(keyPath: "transform.scale")
        bounce.fromValue = 1.32
        bounce.toValue = 1.0
        bounce.mass = 1.0
        bounce.stiffness = 420
        bounce.damping = 18
        bounce.duration = bounce.settlingDuration
        layer.add(bounce, forKey: "Folderit.pinBounce")
    }

    private func setHighlightedName(_ displayName: String, query: String) {
        let baseFont = NSFont.systemFont(ofSize: 13, weight: .medium)
        guard !query.isEmpty, let range = displayName.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else {
            name.font = baseFont
            name.textColor = .labelColor
            name.stringValue = displayName
            return
        }
        let attributed = NSMutableAttributedString(
            string: displayName,
            attributes: [.font: baseFont, .foregroundColor: NSColor.labelColor]
        )
        let nsRange = NSRange(range, in: displayName)
        attributed.addAttributes(
            [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: FolderitPalette.accentText],
            range: nsRange
        )
        name.attributedStringValue = attributed
    }

    private func directoryIconColor(selected: Bool) -> NSColor {
        if selected { return FolderitPalette.accent }
        switch sectionKind {
        case .pinned: return FolderitPalette.accent
        case .finder: return FolderitPalette.accent.withAlphaComponent(0.76)
        case .recentOrHits: return .secondaryLabelColor
        }
    }

    override func mouseEntered(with event: NSEvent) { setHovered(true) }
    override func mouseExited(with event: NSEvent) { setHovered(false) }

    override func viewDidHide() {
        super.viewDidHide()
        setHovered(false)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        shortcutBadge.refreshAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isHovered, !isSelected else { return }
        NSColor.labelColor.withAlphaComponent(0.08).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), xRadius: 12, yRadius: 12).fill()
    }

    private func setHovered(_ hovered: Bool) {
        guard hovered != isHovered else { return }
        isHovered = hovered
        needsDisplay = true
        updatePinVisibility()
        onHover?(hovered)
    }

    private func updatePinVisibility() {
        pin.isHidden = !allowsPin || !isDirectory || !(isPinned || isHovered)
        setAccessibilityChildren(NSAccessibility.unignoredChildren(from: pin.isHidden ? [choose] : [choose, pin]))
        needsLayout = true
    }

    override func layout() {
        super.layout()
        pin.frame = CGRect(x: bounds.maxX - 34, y: bounds.midY - 14, width: 28, height: 28)
        let badgeSize = shortcutBadge.fittingBadgeSize
        let badgeX = isDirectory && allowsPin ? pin.frame.minX - badgeSize.width - 4 : bounds.maxX - badgeSize.width - 8
        shortcutBadge.frame = CGRect(x: badgeX, y: bounds.midY - badgeSize.height / 2, width: badgeSize.width, height: badgeSize.height)

        var titleWidth = isDirectory && allowsPin ? pin.frame.minX : bounds.width
        if !shortcutBadge.isHidden {
            titleWidth = min(titleWidth, shortcutBadge.frame.minX)
        }
        choose.frame = CGRect(x: 0, y: 0, width: pin.isHidden ? bounds.width : pin.frame.minX, height: bounds.height)
        icon.frame = CGRect(x: 10, y: (bounds.height - 19) / 2, width: 19, height: 19)
        name.frame = CGRect(x: 38, y: bounds.midY, width: max(0, titleWidth - 48), height: 17)
        path.frame = CGRect(x: 38, y: bounds.midY - 16, width: max(0, titleWidth - 48), height: 15)
    }
}
