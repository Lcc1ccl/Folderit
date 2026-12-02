import CoreGraphics
import Foundation
import Testing

@testable import FolderitDomain
@testable import FolderitServices

struct RuntimeBehaviorTests {
  @Test("Log metadata redacts path-like values")
  func logMetadataRedactsPathLikeValues() {
    let sanitized = Log.sanitizedMetadata([
      "targetPath": "/Users/example/Secret/Project",
      "values": "/Users/example/Secret/Project | Downloads",
      "bundleID": "com.google.Chrome",
    ])

    #expect(sanitized["targetPath"] == "<redacted-path:Project>")
    #expect(sanitized["values"] == "<redacted-path:Project> | Downloads")
    #expect(sanitized["bundleID"] == "com.google.Chrome")
  }

  @Test("OverlayLayoutEngine positions below the dialog when there is room")
  func overlayLayoutPositionsBelowDialog() {
    let frame = OverlayLayoutEngine.frame(
      for: CGRect(x: 100, y: 400, width: 640, height: 480),
      overlaySize: CGSize(width: 320, height: 180),
      visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 900)
    )

    #expect(frame.origin.x == 100)
    #expect(frame.origin.y == 212)
  }

  @Test("OverlayLayoutEngine flips above and clamps horizontally when needed")
  func overlayLayoutFlipsAndClamps() {
    let frame = OverlayLayoutEngine.frame(
      for: CGRect(x: 1200, y: 90, width: 300, height: 300),
      overlaySize: CGSize(width: 320, height: 180),
      visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 900)
    )

    #expect(frame.maxX <= 1440)
    #expect(frame.minX >= 0)
    #expect(frame.origin.y == 398)
  }

  @Test("Window snapshots convert Quartz top-left coordinates into AppKit bottom-left coordinates")
  func windowSnapshotCoordinatesConvertToAppKitSpace() {
    let converted = SystemWindowSnapshotProvider.appKitBounds(
      fromQuartzBounds: CGRect(x: 120, y: 100, width: 300, height: 200),
      desktopFrame: CGRect(x: 0, y: 0, width: 1440, height: 900)
    )

    #expect(converted.origin.x == 120)
    #expect(converted.origin.y == 600)
    #expect(converted.width == 300)
    #expect(converted.height == 200)
  }

  @Test("Dialog inspector prefers snapshot geometry when AX focused window diverges")
  func dialogInspectorPrefersSnapshotGeometryWhenAXFrameIsMismatched() {
    let preferred = AXDialogInspector.preferredFrame(
      snapshotFrame: CGRect(x: 240, y: 320, width: 680, height: 420),
      axFrame: CGRect(x: 120, y: 120, width: 1280, height: 900)
    )

    #expect(preferred.origin.x == 240)
    #expect(preferred.origin.y == 320)
    #expect(preferred.width == 680)
    #expect(preferred.height == 420)
  }

  @Test("OverlayLayoutEngine right-aligns to the dialog when leading alignment would overflow")
  func overlayLayoutRightAlignsBeforeClamping() {
    let frame = OverlayLayoutEngine.frame(
      for: CGRect(x: 1300, y: 400, width: 180, height: 260),
      overlaySize: CGSize(width: 320, height: 180),
      visibleFrame: CGRect(x: 0, y: 0, width: 1600, height: 900)
    )

    #expect(frame.origin.x == 1160)
    #expect(frame.maxX == 1480)
  }

  @Test("DialogDetector keeps createdAt stable for the same dialog identity")
  @MainActor
  func dialogDetectorStabilizesCreatedAt() {
    let earlier = Date(timeIntervalSince1970: 1)
    let previous = DialogContext(
      id: "dialog-1",
      ownerPID: 1,
      windowID: 7,
      frame: CGRect(x: 10, y: 10, width: 400, height: 300),
      kind: .openPanel,
      appBundleID: "com.google.Chrome",
      createdAt: earlier,
      title: "Open"
    )
    let next = DialogContext(
      id: "dialog-1",
      ownerPID: 1,
      windowID: 7,
      frame: CGRect(x: 12, y: 10, width: 400, height: 300),
      kind: .openPanel,
      appBundleID: "com.google.Chrome",
      createdAt: Date(timeIntervalSince1970: 2),
      title: "Open"
    )

    let stabilized = DialogDetector.stabilized(candidate: next, previous: previous)

    #expect(stabilized?.createdAt == earlier)
    #expect(stabilized?.frame.origin.x == 12)
  }

  @Test("A clicked file must be observably unselected or disabled to report host rejection")
  func distinguishesFileRejectionFromUnavailableSelectionEvidence() {
    #expect(PathTransferService.unconfirmedFileClick(selected: false, confirmationEnabled: true) == .fileSelectionRejected)
    #expect(PathTransferService.unconfirmedFileClick(selected: true, confirmationEnabled: false) == .fileSelectionRejected)
    #expect(PathTransferService.unconfirmedFileClick(selected: nil, confirmationEnabled: nil) == .injectionFailed)
    #expect(PathTransferService.unconfirmedFileClick(selected: true, confirmationEnabled: true) == .injectionFailed)
    let rejection = FolderitError.pathApplyFailed(.fileSelectionRejected)
    #expect(rejection.message(in: .simplifiedChinese) == "当前对话框未接受此文件，请选择符合要求的文件")
    #expect(rejection.localizedDescription == rejection.message(in: .current))
  }

  @Test("A stale dialog never receives navigation input")
  func staleDialogIsRejected() async throws {
    let dialog = DialogContext(id: "closed", ownerPID: -1, windowID: 0, frame: .zero,
                               kind: .openPanel, appBundleID: "com.example.editor")
    await #expect(throws: FolderitError.pathApplyFailed(.dialogUnavailable)) {
      try await PathTransferService().applyDirectory(URL(fileURLWithPath: "/"), to: dialog)
    }
  }

  @Test("Choose Directory rejects file results before interacting with the panel")
  func directoryPanelRejectsFiles() async {
    let dialog = DialogContext(id: "test", ownerPID: -1, windowID: 0, frame: .zero,
                               kind: .chooseDirectory, appBundleID: "com.example.editor")
    await #expect(throws: FolderitError.pathApplyFailed(.unsupportedDialog)) {
      try await PathTransferService().navigate(to: URL(fileURLWithPath: #filePath), in: dialog)
    }
  }
}
