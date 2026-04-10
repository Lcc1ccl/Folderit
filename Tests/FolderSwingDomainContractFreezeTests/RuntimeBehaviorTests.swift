import CoreGraphics
import Foundation
import Testing

@testable import FolderSwingDomain
@testable import FolderSwingServices

struct RuntimeBehaviorTests {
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
      appBundleID: "com.example.app",
      createdAt: earlier,
      title: "Open"
    )
    let next = DialogContext(
      id: "dialog-1",
      ownerPID: 1,
      windowID: 7,
      frame: CGRect(x: 12, y: 10, width: 400, height: 300),
      kind: .openPanel,
      appBundleID: "com.example.app",
      createdAt: Date(timeIntervalSince1970: 2),
      title: "Open"
    )

    let stabilized = DialogDetector.stabilized(candidate: next, previous: previous)

    #expect(stabilized?.createdAt == earlier)
    #expect(stabilized?.frame.origin.x == 12)
  }

  @Test("PathTransferService sends go-to-folder flow and confirms selection")
  func pathTransferSendsExpectedKeySequence() async throws {
    let sender = RecordingPathTransferEventSender()
    let validator = StubPathValidator(existingPaths: ["/Users/lcc/Workspace"])
    let service = PathTransferService(
      eventSender: sender,
      validator: validator,
      sleeper: NoOpPathTransferSleeper()
    )
    let dialog = DialogContext(
      id: "dialog-1",
      ownerPID: 123,
      windowID: 7,
      frame: .zero,
      kind: .openPanel,
      appBundleID: "com.example.app"
    )

    try await service.applyDirectory(URL(fileURLWithPath: "/Users/lcc/Workspace"), to: dialog)

    let events = await sender.events
    #expect(
      events == [
        .keyCombo(keyCode: 5, modifiers: [.maskCommand, .maskShift], pid: 123),
        .text("/Users/lcc/Workspace", pid: 123),
        .key(keyCode: 36, pid: 123),
        .key(keyCode: 36, pid: 123),
      ])
  }

  @Test("PathTransferService rejects missing paths before sending input")
  func pathTransferRejectsMissingPaths() async {
    let sender = RecordingPathTransferEventSender()
    let validator = StubPathValidator(existingPaths: [])
    let service = PathTransferService(
      eventSender: sender,
      validator: validator,
      sleeper: NoOpPathTransferSleeper()
    )
    let dialog = DialogContext(
      id: "dialog-1",
      ownerPID: 123,
      windowID: 7,
      frame: .zero,
      kind: .openPanel,
      appBundleID: "com.example.app"
    )

    await #expect(throws: FolderSwingError.self) {
      try await service.applyDirectory(URL(fileURLWithPath: "/Users/lcc/Missing"), to: dialog)
    }

    let events = await sender.events
    #expect(events.isEmpty)
  }
}

private actor RecordingPathTransferEventSender: PathTransferEventSending {
  enum Event: Equatable {
    case keyCombo(keyCode: CGKeyCode, modifiers: CGEventFlags, pid: pid_t)
    case text(String, pid: pid_t)
    case key(keyCode: CGKeyCode, pid: pid_t)
  }

  private(set) var events: [Event] = []

  func sendKeyCombo(keyCode: CGKeyCode, modifiers: CGEventFlags, to pid: pid_t) async throws {
    events.append(.keyCombo(keyCode: keyCode, modifiers: modifiers, pid: pid))
  }

  func sendText(_ text: String, to pid: pid_t) async throws {
    events.append(.text(text, pid: pid))
  }

  func sendKey(keyCode: CGKeyCode, to pid: pid_t) async throws {
    events.append(.key(keyCode: keyCode, pid: pid))
  }
}

private struct StubPathValidator: PathValidating {
  let existingPaths: Set<String>

  func directoryExists(at url: URL) -> Bool {
    existingPaths.contains(url.path)
  }
}

private struct NoOpPathTransferSleeper: PathTransferSleeping {
  func sleep() async {}
}
