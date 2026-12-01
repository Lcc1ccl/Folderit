import CoreGraphics
import Foundation
import Testing
@testable import FolderitServices

struct SearchOverlayTests {
    @Test("All distinct Finder directories retain focus order above global file matches")
    func sectionsPreservePriorityAndAllWindows() {
        let finder = (1...8).map { URL(fileURLWithPath: "/dir/\($0)/Work", isDirectory: true) }
        let file = finder[0].appendingPathComponent("Work.txt", isDirectory: false)
        let rows = SearchRow.sections(finder: finder + [finder[0]], results: [finder[7], file, file])
        #expect(rows == [.heading("Finder 窗口")] + finder.map(SearchRow.item) + [.heading("搜索结果"), .item(file)])
        #expect(SearchRow.sections(finder: [], results: [file]) == [.heading("搜索结果"), .item(file)])
        #expect(SearchRow.sections(finder: [], results: []).isEmpty)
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
