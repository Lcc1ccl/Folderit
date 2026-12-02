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

  public static let enabledLabel = NSColor(name: "FolderitEnabledLabel") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 67 / 255, green: 219 / 255, blue: 112 / 255, alpha: 1)
    }
    return NSColor(srgbRed: 12 / 255, green: 85 / 255, blue: 47 / 255, alpha: 1)
  }

  public static let disabledLabel = NSColor(name: "FolderitDisabledLabel") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 1, green: 117 / 255, blue: 120 / 255, alpha: 1)
    }
    return NSColor(srgbRed: 153 / 255, green: 30 / 255, blue: 39 / 255, alpha: 1)
  }
}
