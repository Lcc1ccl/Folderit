import AppKit

public enum FolderitPalette {
  public static let accent = NSColor(name: "FolderitAccent") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 167 / 255, green: 180 / 255, blue: 1, alpha: 1)
    }
    return NSColor(srgbRed: 70 / 255, green: 91 / 255, blue: 196 / 255, alpha: 1)
  }

  public static let onAccent = NSColor(name: "FolderitOnAccent") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 25 / 255, green: 26 / 255, blue: 32 / 255, alpha: 1)
    }
    return .white
  }
}
