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
        #expect(rows == [.heading("Finder 窗口")] + finder.map(SearchRow.item) + [.heading("搜索结果"), .item(file)])
        #expect(SearchOverlayResults(query: "Work", pinned: [], finder: [], recent: [], hits: [file]).rows
                == [.heading("搜索结果"), .item(file)])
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
        #expect(results("").rows == [.heading("已钉住"), .item(pin), .heading("Finder 窗口"), .item(finder),
                                       .heading("最近目录"), .item(recent)])
        #expect(results("post").rows == [.heading("已钉住"), .item(pin), .heading("Finder 窗口"), .item(finder),
                                          .heading("搜索结果"), .item(file)])
        #expect(results("post").firstMatch == finder)
        #expect(results("xyz").firstMatch == nil)
        #expect(results("deli").firstMatch == pin)
    }

    @Test("The field remains anchored as results change, including above a dialog")
    func searchFieldStaysUnderPointer() {
        let screen = CGRect(x: -100, y: 24, width: 1500, height: 960)
        let centered = CGRect(x: 180, y: 420, width: 680, height: 360)
        let low = centered.offsetBy(dx: 0, dy: -342)
        for dialog in [centered, low] {
            let collapsed = SearchOverlayPlacement(dialog: dialog, screen: screen, desiredHeight: 40)
            let expanded = SearchOverlayPlacement(dialog: dialog, screen: screen, desiredHeight: 400)
            #expect(collapsed.fieldAtTop == expanded.fieldAtTop)
            #expect(collapsed.fieldAtTop ? collapsed.frame.maxY == expanded.frame.maxY : collapsed.frame.minY == expanded.frame.minY)
            #expect(!expanded.frame.intersects(dialog))
            #expect(screen.contains(expanded.frame))
        }
    }

    @Test("Native directory pin and navigation have independent hit targets",
          .enabled(if: ProcessInfo.processInfo.environment["FOLDERIT_LIVE_OVERLAY"] == "1"))
    @MainActor func nativePinButton() throws {
        let app = NSApplication.shared
        app.finishLaunching()
        let screen = try #require(NSScreen.main)
        let overlay = SearchOverlayController()
        let target = URL(fileURLWithPath: "/Fixture/Deliveries", isDirectory: true)
        let file = target.appendingPathComponent("draft.txt", isDirectory: false)
        var pinned = [URL]()
        var navigations = [URL]()
        func refresh() {
            overlay.update(results: .init(query: "d", pinned: pinned, finder: [], recent: [], hits: [target, file]), status: nil)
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
        #expect(field.accessibilityPerformPress())
        refresh()
        let table = try #require(descendants(content).compactMap { $0 as? NSTableView }.first)
        func controls(in row: Int) throws -> [NSButton] {
            content.layoutSubtreeIfNeeded()
            let cell = try #require(table.view(atColumn: 0, row: row, makeIfNecessary: true))
            cell.layoutSubtreeIfNeeded()
            return descendants(cell).compactMap { $0 as? NSButton }.filter { !$0.isHidden }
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
        let folderControls = try controls(in: 1)
        let pin = try #require(folderControls.first { $0.accessibilityIdentifier() == "Folderit.PinDirectory" })
        let go = try #require(folderControls.first { $0 !== pin })
        #expect(!go.frame.intersects(pin.frame))
        #expect(try controls(in: 2).count == 1)
        try click(pin)
        #expect(pinned == [target])
        #expect(navigations.isEmpty)
        #expect(overlay.isExpanded)
        let undo = try #require(try controls(in: 1).first { $0.accessibilityLabel() == "取消钉住「Deliveries」" })
        try click(undo)
        #expect(pinned.isEmpty && navigations.isEmpty && overlay.isExpanded)
        let choose = try #require(try controls(in: 1).first { $0.accessibilityLabel() == "Deliveries" })
        choose.performClick(nil)
        #expect(navigations == [target])
    }

    @Test("A large file panel keeps the search entry clear of its confirmation controls")
    func largePanelLeavesConfirmationAccessible() {
        let screen = CGRect(x: 0, y: 24, width: 1024, height: 720)
        let dialog = screen.insetBy(dx: 10, dy: 10)
        let placement = SearchOverlayPlacement(dialog: dialog, screen: screen, desiredHeight: 360)
        let buttons = CGRect(x: dialog.maxX - 200, y: dialog.minY, width: 200, height: 64)
        #expect(screen.contains(placement.frame))
        #expect(!placement.frame.intersects(buttons))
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
}
