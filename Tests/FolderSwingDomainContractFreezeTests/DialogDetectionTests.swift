import CoreGraphics
import Testing

@testable import FolderSwingDomain
@testable import FolderSwingServices

struct DialogDetectionTests {
    @Test("Plain application windows are not treated as file dialogs")
    func plainWindowIsRejected() {
        #expect(
            !DialogWindowSemantics.looksLikeFileDialog(
                title: "Downloads",
                role: "AXWindow",
                subrole: "AXStandardWindow"
            )
        )
    }

    @Test("Sheet and dialog roles are treated as file dialogs even when localized")
    func sheetAndDialogRolesAreAccepted() {
        #expect(
            DialogWindowSemantics.looksLikeFileDialog(
                title: "下载",
                role: "AXSheet",
                subrole: "AXUnknown"
            )
        )
        #expect(
            DialogWindowSemantics.looksLikeFileDialog(
                title: nil,
                role: "AXWindow",
                subrole: "AXDialog"
            )
        )
    }

    @Test("Window matching prefers dialog-like candidates with near-identical frames")
    func windowMatchingPrefersDialogSignals() {
        let score = DialogWindowSemantics.matchScore(
            snapshotTitle: nil,
            snapshotBounds: CGRect(x: 100, y: 120, width: 720, height: 520),
            role: "AXSheet",
            subrole: "AXDialog",
            title: "下载",
            frame: CGRect(x: 102, y: 122, width: 720, height: 520)
        )

        #expect(score > 0)
        #expect(
            DialogWindowSemantics.matchScore(
                snapshotTitle: "Downloads",
                snapshotBounds: CGRect(x: 100, y: 120, width: 720, height: 520),
                role: "AXWindow",
                subrole: "AXStandardWindow",
                title: "Downloads",
                frame: CGRect(x: 100, y: 120, width: 720, height: 520)
            ) == 0
        )
    }
}
