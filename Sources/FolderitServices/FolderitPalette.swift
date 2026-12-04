import AppKit

public enum FolderitPalette {
  public static let accent = NSColor(name: "FolderitAccent") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 84 / 255, green: 190 / 255, blue: 1, alpha: 1)
    }
    return NSColor(srgbRed: 52 / 255, green: 173 / 255, blue: 1, alpha: 1)
  }

  public static let accentText = NSColor(name: "FolderitAccentText") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 84 / 255, green: 190 / 255, blue: 1, alpha: 1)
    }
    return NSColor(srgbRed: 10 / 255, green: 116 / 255, blue: 201 / 255, alpha: 1)
  }

  public static let onAccent = NSColor(name: "FolderitOnAccent") { appearance in
    if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
      return NSColor(srgbRed: 8 / 255, green: 25 / 255, blue: 41 / 255, alpha: 1)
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
