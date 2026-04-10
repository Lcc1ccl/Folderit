import Testing

@testable import FolderSwingServices

struct OverlayPanelInteractionPolicyTests {
  @Test("Default overlay interaction keeps the host dialog active while allowing direct clicks")
  func defaultPolicyPreservesFocusForClickFlow() {
    let policy = OverlayPanelInteractionPolicy.default

    #expect(policy.ordersFrontRegardless)
    #expect(policy.acceptsFirstMouse)
    #expect(policy.allowsBackgroundDragging)
    #expect(!policy.canBecomeKey)
    #expect(!policy.canBecomeMain)
  }
}
