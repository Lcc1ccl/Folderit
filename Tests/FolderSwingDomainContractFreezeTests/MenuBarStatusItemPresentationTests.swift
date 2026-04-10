import Testing

@testable import FolderSwingServices

struct MenuBarStatusItemPresentationTests {
  @Test("Default menu bar status item is icon-only but still discoverable")
  func defaultPresentationIsIconOnly() {
    let presentation = MenuBarStatusItemPresentation.default

    #expect(presentation.itemLength == .square)
    #expect(presentation.content == .symbol(systemName: "folder"))
    #expect(presentation.toolTip == "FolderSwing")
    #expect(presentation.accessibilityLabel == "FolderSwing")
  }
}
