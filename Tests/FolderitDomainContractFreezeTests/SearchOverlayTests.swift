import CoreGraphics
import AppKit
import Foundation
import FolderitDomain
import Testing
@testable import FolderitServices

struct SearchOverlayTests {
    @Test("All distinct Finder directories retain focus order above global file matches")
    func sectionsPreservePriorityAndAllWindows() {
        let finder = (1...8).map { URL(fileURLWithPath: "/dir/\($0)/Work", isDirectory: true) }
        let file = finder[0].appendingPathComponent("Work.txt", isDirectory: false)
        let rows = SearchOverlayResults(query: "Work", pinned: [], finder: finder + [finder[0]], recent: [],
                                        hits: [finder[7], file, file]).rows
        #expect(rows == [.heading(.finder)] + finder.map(SearchRow.item) + [.heading(.results), .item(file)])
        #expect(SearchOverlayResults(query: "Work", pinned: [], finder: [], recent: [], hits: [file]).rows
                == [.heading(.results), .item(file)])
        #expect(SearchOverlayResults(query: "", pinned: [], finder: [], recent: [], hits: []).rows.isEmpty)
    }

    @Test func pinsStayVisibleButOnlyMatchesAreInitiallySelected() {
        let pin = URL(fileURLWithPath: "/Deliveries", isDirectory: true)
        let finder = URL(fileURLWithPath: "/Posters", isDirectory: true)
        let recent = URL(fileURLWithPath: "/Archive", isDirectory: true)
        let file = finder.appendingPathComponent("Poster.png", isDirectory: false)
        func results(_ query: String) -> SearchOverlayResults {
            SearchOverlayResults(query: query, pinned: [pin], finder: [pin, finder],
                                 recent: [pin, finder, recent], hits: query == "post" ? [finder, file] : [])
        }
        #expect(results("").rows == [.heading(.pinned), .item(pin), .heading(.finder), .item(finder),
                                       .heading(.recents), .item(recent)])
        #expect(results("post").rows == [.heading(.pinned), .item(pin), .heading(.finder), .item(finder),
                                          .heading(.results), .item(file)])
        #expect(results("post").firstMatch == finder)
        #expect(results("xyz").firstMatch == nil)
        #expect(results("deli").firstMatch == pin)
    }

    @Test("The field remains anchored as results change, including above a dialog")
    func searchFieldStaysUnderPointer() {
        let screen = CGRect(x: -100, y: 24, width: 1500, height: 960)
        let centered = CGRect(x: 180, y: 420, width: 680, height: 360)
        let low = centered.offsetBy(dx: 0, dy: -342)
        for (dialog, isBelow) in [(centered, true), (low, false)] {
            let placement = SearchOverlayPlacement(dialog: dialog, screen: screen)
            let collapsed = placement.fittingHeight(44)
            let expanded = placement.fittingHeight(400)
            #expect(placement.fieldAtTop == isBelow)
            #expect(expanded.minX == dialog.minX)
            #expect(isBelow ? collapsed.maxY == expanded.maxY : collapsed.minY == expanded.minY)
            #expect(!expanded.intersects(dialog))
            #expect(screen.contains(expanded))
        }
    }

    @Test("Horizontal mode prefers the right when it fits and flips left as the dialog moves")
    func horizontalFollowsDialogEdges() {
        let screen = CGRect(x: -1500, y: 24, width: 1500, height: 960)
        let centered = CGRect(x: screen.minX + 480, y: 310, width: 600, height: 360)
        for (dialog, onRight) in [(centered, true), (centered.offsetBy(dx: 280, dy: 0), false)] {
            let placement = SearchOverlayPlacement(dialog: dialog, screen: screen, position: .horizontal)
            let collapsed = placement.fittingHeight(44)
            let expanded = placement.fittingHeight(400)
            #expect(placement.fieldAtTop)
            #expect(collapsed.maxY == dialog.maxY && expanded.maxY == dialog.maxY)
            #expect(onRight ? expanded.minX == dialog.maxX + 5 : expanded.maxX == dialog.minX - 5)
            #expect(expanded.width == SearchOverlayPlacement.preferredWidth)
            #expect(!expanded.intersects(dialog) && screen.contains(expanded))
        }
    }

    @Test("Horizontal mode narrows to fit the side or uses free space above if both sides are too narrow")
    func horizontalAdaptsToNarrowSideMargins() {
        let screen = CGRect(x: -1280, y: 0, width: 1280, height: 760)
        let dialog = CGRect(x: screen.minX + 150, y: 60, width: 875, height: 360)
        let narrow = SearchOverlayPlacement(dialog: dialog, screen: screen, position: .horizontal)
        #expect(narrow.fieldAtTop)
        #expect(narrow.frame.minX == dialog.maxX + 5 && narrow.frame.maxX == screen.maxX)
        #expect(narrow.frame.width == 250 && screen.contains(narrow.frame))

        let wide = dialog.insetBy(dx: -45, dy: 0)
        let fallback = SearchOverlayPlacement(dialog: wide, screen: screen, position: .horizontal)
        #expect(!fallback.fieldAtTop)
        #expect(fallback.frame.minX == wide.minX && fallback.frame.minY == wide.maxY + 5)
        #expect(!fallback.frame.intersects(wide) && screen.contains(fallback.frame))
    }

    @Test("Alignment applies to vertical placement while horizontal mode still follows the dialog side")
    func attachmentAndAlignmentPreferencesWorkTogether() {
        let screen = CGRect(x: 0, y: 0, width: 1600, height: 1000)
        let dialog = CGRect(x: 400, y: 360, width: 700, height: 300)
        let vertical = SearchOverlayPlacement(dialog: dialog, screen: screen, position: .vertical,
                                              horizontalPlacement: .centered)
        let horizontal = SearchOverlayPlacement(dialog: dialog, screen: screen, position: .horizontal,
                                                horizontalPlacement: .centered)
        #expect(vertical.frame.midX == dialog.midX)
        #expect(horizontal.frame.minX == dialog.maxX + 5)
        #expect(!vertical.frame.intersects(dialog) && !horizontal.frame.intersects(dialog))
    }

    @Test("A visible search panel repositions without collapsing when switched to horizontal",
          .enabled(if: ProcessInfo.processInfo.environment["FOLDERIT_LIVE_OVERLAY"] == "1"))
    @MainActor func nativePositionSwitch() throws {
        let app = NSApplication.shared
        app.finishLaunching()
        let screen = try #require(NSScreen.main?.visibleFrame)
        let anchor = CGRect(x: screen.minX + 60, y: screen.midY, width: screen.width / 2, height: 160).integral
        let overlay = SearchOverlayController()
        func show(at frame: CGRect) {
            overlay.show(dialog: .init(id: "position-test", ownerPID: getpid(), windowID: 0, frame: frame,
                                       kind: .openPanel, appBundleID: "fixture"))
        }
        defer { overlay.hide() }
        show(at: anchor)
        let panel = try #require(app.windows.first { $0.title == "Folderit" && $0.isVisible })
        #expect(panel.frame.maxY == anchor.minY - 5)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        let content = try #require(panel.contentView)
        let field = try #require(descendants(content).compactMap { $0 as? NSSearchField }.first)
        #expect(field.accessibilityPerformPress())
        let folder = URL(fileURLWithPath: "/Fixture/Deliveries", isDirectory: true)
        overlay.update(results: .init(query: "", pinned: [], finder: [folder], recent: [], hits: []), status: nil)
        let expandedHeight = panel.frame.height
        #expect(expandedHeight > 44)

        overlay.position = .horizontal
        #expect(panel.frame.minX == anchor.maxX + 5 && panel.frame.maxY == anchor.maxY)
        #expect(overlay.isExpanded && panel.frame.height == expandedHeight)
        let moved = anchor.offsetBy(dx: (screen.maxX - anchor.maxX - 60).rounded(.down), dy: 0)
        show(at: moved)
        #expect(panel.frame.maxX == moved.minX - 5)
        #expect(overlay.isExpanded && panel.frame.height == expandedHeight)
    }

    @Test("Native directory controls follow hover and pin state without changing selection",
          .enabled(if: ProcessInfo.processInfo.environment["FOLDERIT_LIVE_OVERLAY"] == "1"))
    @MainActor func nativePinButton() throws {
        let app = NSApplication.shared
        app.finishLaunching()
        let screen = try #require(NSScreen.main)
        let overlay = SearchOverlayController()
        overlay.updateLanguage(.simplifiedChinese)
        let target = URL(fileURLWithPath: "/Fixture/Deliveries", isDirectory: true)
        let file = target.appendingPathComponent("draft.txt", isDirectory: false)
        var pinned = [URL]()
        var navigations = [URL]()
        var query = ""
        func refresh() {
            overlay.update(results: .init(query: query, pinned: pinned, finder: [], recent: [target], hits: [target, file]),
                           status: nil)
        }
        overlay.onTogglePin = { url in pinned = pinned.isEmpty ? [url] : []; refresh() }
        overlay.onSelect = { navigations.append($0) }
        overlay.show(dialog: .init(id: "pin-test", ownerPID: getpid(), windowID: 0,
                                   frame: .init(x: screen.frame.midX - 180, y: screen.frame.midY, width: 360, height: 160),
                                   kind: .openPanel, appBundleID: "fixture"))
        defer { overlay.hide() }
        let panel = try #require(app.windows.first { $0.title == "Folderit" && $0.isVisible })
        let content = try #require(panel.contentView)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        let field = try #require(descendants(content).compactMap { $0 as? NSSearchField }.first)
        #expect(field.placeholderString == "搜索文件或文件夹")
        #expect(field.accessibilityPerformPress())
        refresh()
        let table = try #require(descendants(content).compactMap { $0 as? NSTableView }.first)
        func cell(in row: Int) throws -> NSView {
            content.layoutSubtreeIfNeeded()
            let cell = try #require(table.view(atColumn: 0, row: row, makeIfNecessary: true))
            cell.layoutSubtreeIfNeeded()
            return cell
        }
        func controls(in row: Int) throws -> [NSButton] {
            try descendants(cell(in: row)).compactMap { $0 as? NSButton }.filter { !$0.isHidden }
        }
        func hover(_ active: Bool, row: Int) throws {
            let cell = try cell(in: row)
            let area = try #require(cell.trackingAreas.first { $0.owner === cell })
            #expect(area.options.contains([.mouseEnteredAndExited, .inVisibleRect, .activeAlways]))
            let location = cell.convert(CGPoint(x: cell.bounds.midX, y: cell.bounds.midY), to: nil)
            let event = try #require(NSEvent.enterExitEvent(with: active ? .mouseEntered : .mouseExited,
                location: location, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
            if active { cell.mouseEntered(with: event) }
            else { cell.mouseExited(with: event) }
        }
        func click(_ button: NSButton) throws {
            let location = button.convert(CGPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
            let hit = content.hitTest(content.convert(location, from: nil))
            #expect(hit === button)
            // Send both phases to the fixture window. Newer AppKit controls can
            // return from mouseDown before consuming the separately delivered up.
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try #require(NSEvent.mouseEvent(with: type, location: location, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
                app.postEvent(event, atStart: false)
            }
            let until = Date().addingTimeInterval(0.4)
            while let event = app.nextEvent(matching: [.leftMouseDown, .leftMouseUp], until: until, inMode: .default, dequeue: true) {
                try #require(event.window === panel)
                app.sendEvent(event)
                if event.type == .leftMouseUp { break }
            }
        }
        #expect(table.selectedRow == -1)
        try hover(false, row: 1)
        let unhovered = try controls(in: 1)
        #expect(unhovered.count == 1)
        #expect(unhovered.first?.accessibilityCustomActions()?.first?.name == "钉住")
        try hover(true, row: 1)
        let folderControls = try controls(in: 1)
        let pin = try #require(folderControls.first { $0.accessibilityIdentifier() == "Folderit.PinDirectory" })
        let go = try #require(folderControls.first { $0 !== pin })
        #expect(!go.frame.intersects(pin.frame))
        #expect(table.selectedRow == -1)
        try hover(false, row: 1)
        #expect(try controls(in: 1).count == 1)
        try hover(true, row: 1)
        try click(pin)
        #expect(pinned == [target])
        #expect(navigations.isEmpty && overlay.isExpanded && table.selectedRow == -1)
        try hover(false, row: 1)
        let undo = try #require(try controls(in: 1).first { $0.accessibilityLabel() == "取消钉住「Deliveries」" })
        #expect(undo.contentTintColor == FolderitPalette.accent)
        try click(undo)
        #expect(pinned.isEmpty && navigations.isEmpty && overlay.isExpanded)
        #expect(overlay.control(field, textView: NSTextView(), doCommandBy: #selector(NSResponder.moveDown(_:))))
        #expect(table.selectedRow == 1)
        query = "d"
        refresh()
        #expect(table.selectedRow == 1)
        try hover(true, row: 2)
        #expect(try controls(in: 2).count == 1)
        #expect(table.selectedRow == 1)
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        overlay.updateLanguage(.spanish)
        #expect(field.placeholderString == "Buscar archivos o carpetas")
        #expect(table.selectedRow == 1)
        let choose = try #require(try controls(in: 1).first { $0.accessibilityLabel() == "Deliveries" })
        choose.performClick(nil)
        #expect(navigations == [target])
    }

    @Test("A large file panel keeps the search entry clear of its confirmation controls")
    func largePanelLeavesConfirmationAccessible() {
        let screen = CGRect(x: 0, y: 24, width: 1024, height: 720)
        let dialog = screen.insetBy(dx: 10, dy: 10)
        let buttons = CGRect(x: dialog.maxX - 200, y: dialog.minY, width: 200, height: 64)
        for position in [SearchOverlayPosition.vertical, .horizontal] {
            let placement = SearchOverlayPlacement(dialog: dialog, screen: screen, position: position, desiredHeight: 360)
            #expect(screen.contains(placement.frame))
            #expect(!placement.frame.intersects(buttons))
        }
    }

    @Test("A tall dialog leaves a narrower search panel in the side margin")
    func useSideMarginBeforeCoveringHost() {
        let screen = CGRect(x: -1280, y: 0, width: 1280, height: 760)
        let dialog = CGRect(x: screen.minX + 180, y: 60, width: 860, height: 640)
        let placement = SearchOverlayPlacement(dialog: dialog, screen: screen, desiredHeight: 400)
        #expect(screen.contains(placement.frame))
        #expect(!placement.frame.intersects(dialog))
        #expect(placement.frame.width >= 220)
    }

    @Test("A panel crossing a screen edge keeps every search control within the visible frame")
    func displacedDialogsStayOnScreen() {
        let screen = CGRect(x: -1280, y: 0, width: 1280, height: 760)
        for (x, y) in [(-2100.0, 805.0), (500.0, -900.0), (-2500.0, 15.0), (250.0, 10.0)] {
            let dialog = CGRect(x: x, y: y, width: 650, height: 740)
            let placement = SearchOverlayPlacement(dialog: dialog, screen: screen, desiredHeight: 330)
            #expect(screen.contains(placement.frame))
        }
    }

    @Test("Double-tapping Option cleanly toggles focus while chords and holds are ignored")
    func optionTapDetectorBehavior() {
        var detector = OptionTapDetector()
        func step(_ flags: NSEvent.ModifierFlags, _ t: TimeInterval) -> Bool {
            detector.handleFlagsChanged(flags, timestamp: t)
        }

        #expect(!step([.option], 1.00))
        #expect(!step([], 1.08))
        #expect(!step([.option], 1.18))
        #expect(step([], 1.25))

        #expect(!step([.option], 2.00))
        #expect(!step([], 2.40))
        #expect(!step([.option], 2.45))
        #expect(!step([], 2.50))

        #expect(!step([.option], 3.00))
        detector.recordNonModifierEvent()
        #expect(!step([], 3.05))
        #expect(!step([.option], 3.12))
        #expect(!step([], 3.18))

        #expect(!step([.command, .option], 4.00))
        #expect(!step([.option], 4.05))
        #expect(!step([], 4.10))
        #expect(!step([.option], 4.16))
        #expect(!step([], 4.22))
    }

    @Test("Liquid glass radii, auto-navigation echo, and Option+1 shortcut stay consistent",
          .enabled(if: ProcessInfo.processInfo.environment["FOLDERIT_LIVE_OVERLAY"] == "1"))
    @MainActor func liquidGlassAndShortcuts() throws {
        let app = NSApplication.shared
        app.finishLaunching()
        let screen = try #require(NSScreen.main)
        let overlay = SearchOverlayController()
        let first = URL(fileURLWithPath: "/Fixture/Alpha", isDirectory: true)
        let second = URL(fileURLWithPath: "/Fixture/Bravo", isDirectory: true)
        var selections = [URL]()
        overlay.onSelect = { selections.append($0) }
        overlay.show(dialog: .init(id: "liquid-test", ownerPID: getpid(), windowID: 0,
                                   frame: .init(x: screen.frame.midX - 180, y: screen.frame.midY, width: 360, height: 160),
                                   kind: .openPanel, appBundleID: "fixture"))
        defer { overlay.hide() }

        #expect(overlay.surfaceCornerRadiusForTesting == 22)
        overlay.showAutoNavigationEcho(for: first)
        #expect(overlay.isEchoVisibleForTesting)
        #expect(overlay.echoTextForTesting == "已跟随至「Alpha」")

        overlay.toggleKeyboardFocus()
        #expect(overlay.isExpanded)
        #expect(!overlay.isEchoVisibleForTesting)
        #expect(overlay.surfaceCornerRadiusForTesting == 20)

        overlay.update(results: .init(query: "", pinned: [first], finder: [second], recent: [], hits: []), status: nil)

        let panel = try #require(app.windows.first { $0.title == "Folderit" && $0.isVisible })
        let content = try #require(panel.contentView)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap { descendants($0) } }
        let field = try #require(descendants(content).compactMap { $0 as? NSSearchField }.first)

        let shortcut = try #require(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.option],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber,
            context: nil,
            characters: "¡",
            charactersIgnoringModifiers: "1",
            isARepeat: false,
            keyCode: 18
        ))
        panel.sendEvent(shortcut)
        #expect(selections == [first])
        #expect(field.stringValue.isEmpty)

        overlay.collapse()
        #expect(!overlay.isExpanded)
        #expect(overlay.surfaceCornerRadiusForTesting == 22)

        let expectedGlassAt85 = if #available(macOS 26.0, *) {
            !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        } else {
            false
        }
        #expect(overlay.isShortcutHintVisibleForTesting)
        overlay.applyStylePreferences(glassTransparency: 0.0, horizontalPlacement: .centered, showsShortcutHint: false)
        #expect(!overlay.usesGlassForTesting)
        #expect(overlay.glassTransparencyForTesting == 0.0)
        #expect(!overlay.isShortcutHintVisibleForTesting)

        overlay.applyStylePreferences(glassTransparency: 0.85, horizontalPlacement: .leading, showsShortcutHint: true)
        #expect(overlay.usesGlassForTesting == expectedGlassAt85)
        #expect(abs(overlay.glassTransparencyForTesting - 0.85) < 0.001)
        #expect(overlay.isShortcutHintVisibleForTesting)

        if #available(macOS 27.0, *) {
            let glass = try #require(descendants(content).compactMap { $0 as? NSGlassEffectView }.first)
            #expect(glass.value(forKey: "effectIsInteractive") as? Bool == true)
        }
    }

    @Test("Centered horizontal placement centers under wide dialogs and clamps to screen bounds")
    func centeredHorizontalPlacement() {
        let screen = CGRect(x: 0, y: 24, width: 1200, height: 800)
        let centeredDialog = CGRect(x: 200, y: 300, width: 600, height: 320)
        let centered = SearchOverlayPlacement(dialog: centeredDialog, screen: screen, desiredHeight: 44, horizontalPlacement: .centered)
        #expect(centered.frame.midX == centeredDialog.midX)

        let edgeDialog = CGRect(x: 10, y: 300, width: 200, height: 320)
        let clampedLeading = SearchOverlayPlacement(dialog: edgeDialog, screen: screen, desiredHeight: 44, horizontalPlacement: .centered)
        #expect(clampedLeading.frame.minX == screen.minX)

        let rightEdgeDialog = CGRect(x: 1050, y: 300, width: 200, height: 320)
        let clampedTrailing = SearchOverlayPlacement(dialog: rightEdgeDialog, screen: screen, desiredHeight: 44, horizontalPlacement: .centered)
        #expect(clampedTrailing.frame.maxX == screen.maxX)
    }

    @Test("Palette resolves Listary sky-blue tokens consistently in Light and Dark appearances")
    func skyBluePaletteResolution() throws {
        func rgb(_ color: NSColor, appearanceName: NSAppearance.Name) throws -> (Int, Int, Int) {
            let appearance = try #require(NSAppearance(named: appearanceName))
            var resolved: NSColor?
            appearance.performAsCurrentDrawingAppearance {
                resolved = color.usingColorSpace(.sRGB)
            }
            let srgb = try #require(resolved)
            return (
                Int((srgb.redComponent * 255).rounded()),
                Int((srgb.greenComponent * 255).rounded()),
                Int((srgb.blueComponent * 255).rounded())
            )
        }

        #expect(try rgb(FolderitPalette.accent, appearanceName: .aqua) == (52, 173, 255))
        #expect(try rgb(FolderitPalette.accent, appearanceName: .darkAqua) == (84, 190, 255))
        #expect(try rgb(FolderitPalette.accentText, appearanceName: .aqua) == (10, 116, 201))
        #expect(try rgb(FolderitPalette.accentText, appearanceName: .darkAqua) == (84, 190, 255))
        #expect(try rgb(FolderitPalette.onAccent, appearanceName: .aqua) == (255, 255, 255))
        #expect(try rgb(FolderitPalette.onAccent, appearanceName: .darkAqua) == (8, 25, 41))
    }
}
