import Foundation

public struct MenuBarStatusItemPresentation: Equatable, Sendable {
  public enum Content: Equatable, Sendable {
    case symbol(systemName: String)
  }

  public enum ItemLength: Equatable, Sendable {
    case square
    case variable
  }

  public static let `default` = Self(
    content: .symbol(systemName: "folder"),
    itemLength: .square,
    toolTip: "FolderSwing",
    accessibilityLabel: "FolderSwing"
  )

  public let content: Content
  public let itemLength: ItemLength
  public let toolTip: String
  public let accessibilityLabel: String

  public init(
    content: Content,
    itemLength: ItemLength,
    toolTip: String,
    accessibilityLabel: String
  ) {
    self.content = content
    self.itemLength = itemLength
    self.toolTip = toolTip
    self.accessibilityLabel = accessibilityLabel
  }
}
