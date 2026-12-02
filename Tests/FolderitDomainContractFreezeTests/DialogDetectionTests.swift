import CoreGraphics
import Foundation
import Testing

@testable import FolderitDomain
@testable import FolderitServices

struct DialogDetectionTests {
    @Test("A transient AX match is inspected once per candidate")
    @MainActor
    func transientDialogRead() {
        let snapshots = [1, 2, 3].map { id in
            WindowSnapshot(windowID: UInt32(id), ownerPID: 42, title: nil,
                           bounds: CGRect(x: 0, y: id, width: 640, height: 300), layer: 0, isOnScreen: true)
        }
        var inspected: [UInt32] = []
        let result = DialogDetector.firstDialog(in: snapshots) { snapshot in
            let alreadyRead = inspected.contains(snapshot.windowID)
            inspected.append(snapshot.windowID)
            guard !alreadyRead, snapshot.windowID == 2 else { return nil }
            return DialogContext(id: "transient", ownerPID: 42, windowID: 2, frame: snapshot.bounds,
                                 kind: .openPanel, appBundleID: "com.example.editor")
        }
        #expect(result?.id == "transient")
        #expect(inspected == [1, 2])
    }

    @Test("Only explicit extension filters constrain file results")
    func explicitFileTypeFilters() {
        #expect(StandardFilePanel.extensionFilter(in: "Images (*.PNG; *.jpg)") == ["png", "jpg"])
        #expect(StandardFilePanel.extensionFilter(in: "All files (*.*)") == nil)
        #expect(StandardFilePanel.extensionFilter(in: "Pictures") == nil)
    }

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

    @Test("Generic sheet and dialog roles are not treated as file dialogs without file-dialog semantics")
    func genericSheetAndDialogRolesAreRejected() {
        #expect(
            !DialogWindowSemantics.looksLikeFileDialog(
                title: "下载",
                role: "AXSheet",
                subrole: "AXUnknown"
            )
        )
        #expect(
            !DialogWindowSemantics.looksLikeFileDialog(
                title: nil,
                role: "AXWindow",
                subrole: "AXDialog"
            )
        )
    }

    @Test("Title-only open and save words do not classify ordinary windows as file dialogs")
    func titleOnlyFileWordsAreRejected() {
        for title in ["OpenAI", "Open project docs", "Save article", "Folder notes"] {
            #expect(
                !DialogWindowSemantics.looksLikeFileDialog(
                    title: title,
                    role: "AXWindow",
                    subrole: "AXStandardWindow"
                )
            )
        }
    }

    @Test("Ordinary windows with generic action buttons are not file dialogs")
    func ordinaryWindowsWithGenericButtonsAreRejected() {
        #expect(
            !DialogWindowSemantics.looksLikeFileDialog(
                title: "Open project docs",
                role: "AXWindow",
                subrole: "AXStandardWindow",
                buttonTitles: ["Open"]
            )
        )
        #expect(
            !DialogWindowSemantics.looksLikeFileDialog(
                title: "Save article",
                role: "AXWindow",
                subrole: "AXStandardWindow",
                buttonTitles: ["Save"]
            )
        )
    }

    @Test("Button titles can disambiguate save and open panels when window titles are generic")
    func buttonTitlesDisambiguateDialogKinds() {
        #expect(
            DialogWindowSemantics.inferKind(
                title: "ChatGPT - 产品调研",
                role: "AXSheet",
                subrole: nil,
                buttonTitles: ["取消", "保存"]
            ) == .savePanel
        )

        #expect(
            DialogWindowSemantics.inferKind(
                title: "ChatGPT - 产品调研",
                role: "AXSheet",
                subrole: nil,
                buttonTitles: ["取消", "打开"]
            ) == .openPanel
        )
    }

    @Test("Localized Choose buttons classify directory pickers", arguments: ["선택", "選択", "Seleccionar", "Escolher"])
    func localizedChooseButtons(button: String) {
        #expect(DialogWindowSemantics.inferKind(title: nil, role: "AXSheet", subrole: nil,
                                                buttonTitles: [button]) == .chooseDirectory)
        #expect(DialogWindowSemantics.inferKind(title: nil, role: "AXSheet", subrole: nil,
                                                buttonTitles: [button + "…"]) == .unknown)
        #expect(!DialogWindowSemantics.looksLikeFileDialog(title: nil, role: "AXWindow", subrole: "AXStandardWindow",
                                                          buttonTitles: [button]))
    }

    @Test("Window matching prefers dialog-like candidates with near-identical frames")
    func windowMatchingPrefersDialogSignals() {
        let score = DialogWindowSemantics.matchScore(
            snapshotTitle: nil,
            snapshotBounds: CGRect(x: 100, y: 120, width: 720, height: 520),
            role: "AXSheet",
            subrole: "AXDialog",
            title: "下载",
            buttonTitles: ["取消", "打开"],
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

@Test("AX sheet transitions can only bridge the same visible foreground window")
func transitionRequiresOriginalWindow() {
    let dialog = DialogContext(id: "trial", ownerPID: 7, windowID: 12, frame: .zero,
                               kind: .openPanel, appBundleID: "trial")
    let snapshot = WindowSnapshot(windowID: 12, ownerPID: 7, title: nil, bounds: .zero, layer: 0, isOnScreen: true)
    #expect(DialogDetector.canBridgeAXTransition(dialog: dialog, foregroundPID: 7, snapshots: [snapshot]))
    #expect(!DialogDetector.canBridgeAXTransition(dialog: dialog, foregroundPID: 8, snapshots: [snapshot]))
    #expect(!DialogDetector.canBridgeAXTransition(dialog: dialog, foregroundPID: 7, snapshots: []))
}
