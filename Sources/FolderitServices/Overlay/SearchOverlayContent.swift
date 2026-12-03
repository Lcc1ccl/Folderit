import AppKit
import CoreGraphics
import FolderitDomain
import Foundation

public enum SearchOverlayStatus: Equatable, Sendable {
    case prompt, noResults, searching, navigating, finderUnavailable
    case searchFailed(String), navigationFailed(String), recentsUnavailable(String)
    case finderSearchStatus(String)

    func message(in language: FolderitLanguage) -> String {
        switch self {
        case .prompt: language.text("search.prompt")
        case .noResults: language.text("search.noResults")
        case .searching: language.text("search.searching")
        case .navigating: language.text("search.navigating")
        case .finderUnavailable: language.text("search.finderUnavailable")
        case let .recentsUnavailable(reason): language.text("search.recentsUnavailable", reason)
        case let .searchFailed(message), let .navigationFailed(message), let .finderSearchStatus(message): message
        }
    }

    var canRetry: Bool {
        switch self {
        case .searchFailed, .finderUnavailable, .recentsUnavailable: true
        default: false
        }
    }
}

enum SearchRow: Equatable {
    enum Section: String {
        case pinned = "search.section.pinned"
        case finder = "search.section.finder"
        case recents = "search.section.recents"
        case results = "search.section.results"
        case currentDirectory = "search.section.currentDirectory"
        case otherLocations = "search.section.otherLocations"
    }

    case heading(Section)
    case item(URL)

    var url: URL? {
        if case let .item(url) = self { return url }
        return nil
    }

    var height: CGFloat { url == nil ? 27 : 46 }

}

public struct SearchOverlayResults: Equatable {
    public let query: String
    public let pinned: [URL]
    public let finder: [URL]
    public let bottom: [URL]
    private let inFinder: Bool

    public init(query: String, pinned: [URL], finder: [URL], recent: [URL], hits: [URL]) {
        self.init(query: query, pinned: pinned,
                  finder: finder.filter { query.isEmpty || $0.path.localizedCaseInsensitiveContains(query) },
                  bottom: query.isEmpty ? recent : hits, inFinder: false)
    }

    init(query: String, currentDirectory: [URL], otherLocations: [URL]) {
        self.init(query: query, pinned: [], finder: currentDirectory, bottom: otherLocations, inFinder: true)
    }

    private init(query: String, pinned: [URL], finder: [URL], bottom: [URL], inFinder: Bool) {
        self.query = query
        self.inFinder = inFinder
        var seen = Set<String>()
        func distinct(_ urls: [URL]) -> [URL] {
            urls.filter { seen.insert($0.standardizedFileURL.path).inserted }
        }
        self.pinned = distinct(pinned)
        self.finder = distinct(finder)
        self.bottom = distinct(bottom)
    }

    var rows: [SearchRow] {
        var rows = [SearchRow]()
        let sections: [(SearchRow.Section, [URL])] = inFinder
            ? [(.currentDirectory, finder), (.otherLocations, bottom)]
            : [(.pinned, pinned), (.finder, finder), (query.isEmpty ? .recents : .results, bottom)]
        for (section, items) in sections where !items.isEmpty {
            rows.append(.heading(section))
            rows.append(contentsOf: items.map(SearchRow.item))
        }
        return rows
    }

    /// Pins stay visible during a query. Return should initially target a match.
    public var firstMatch: URL? {
        pinned.first { query.isEmpty || $0.path.localizedCaseInsensitiveContains(query) } ?? finder.first ?? bottom.first
    }
}

public enum SearchOverlayPosition: String, CaseIterable, Identifiable, Sendable {
    case vertical, horizontal

    public var id: Self { self }
}

public enum OverlayHorizontalPlacement: String, CaseIterable, Identifiable, Sendable {
    case leading
    case centered

    public var id: Self { self }

    public var title: String {
        switch self {
        case .leading: "靠左"
        case .centered: "居中"
        }
    }
}

struct SearchOverlayPlacement {
    static let preferredWidth: CGFloat = 352
    let frame: CGRect
    let fieldAtTop: Bool

    /// Pick the edge using the available space rather than the result count. The search
    /// field stays under the pointer as typing changes the height of the list.
    init(dialog: CGRect, screen: CGRect, position: SearchOverlayPosition = .vertical,
         desiredHeight: CGFloat = .greatestFiniteMagnitude,
         horizontalPlacement: OverlayHorizontalPlacement = .leading) {
        let gap: CGFloat = 5
        let minimumHeight: CGFloat = 150
        let width = min(Self.preferredWidth, screen.width)
        let preferredX = horizontalPlacement == .centered ? (dialog.midX - width / 2) : dialog.minX
        let x = min(max(preferredX, screen.minX), screen.maxX - width)
        let bottomEdge = min(dialog.minY - gap, screen.maxY)
        let topEdge = max(dialog.maxY + gap, screen.minY)
        let below = bottomEdge - screen.minY
        let above = screen.maxY - topEdge
        let left = dialog.minX - gap - screen.minX
        let right = screen.maxX - dialog.maxX - gap
        let hasSideRoom = max(left, right) >= 220
        let maxHeight = min(desiredHeight, screen.height)

        if max(below, above) >= minimumHeight && (position == .vertical || !hasSideRoom) {
            fieldAtTop = below >= above
            let height = min(maxHeight, max(below, above))
            frame = CGRect(x: x, y: fieldAtTop ? bottomEdge - height : topEdge, width: width, height: height)
        } else {
            // Without enough room outside, use the upper left to keep the dialog's
            // confirmation controls at the lower right clear.
            var panelWidth = width
            var panelX = x
            if hasSideRoom {
                let placeRight = (position == .horizontal && right >= width) || right >= left
                panelWidth = min(width, placeRight ? right : left)
                panelX = placeRight ? dialog.maxX + gap : dialog.minX - gap - panelWidth
            }
            let top = min(max(dialog.maxY, screen.minY + minimumHeight), screen.maxY)
            let height = min(maxHeight, top - screen.minY)
            let originX = min(max(screen.minX, panelX), screen.maxX - panelWidth)
            frame = CGRect(x: originX, y: top - height, width: panelWidth, height: height)
            fieldAtTop = true
        }
    }

    init?(finder: CGRect, screen: CGRect) {
        let visible = finder.intersection(screen)
        guard visible.width >= 174, visible.height >= 68 else { return nil }
        let inset = visible.insetBy(dx: 12, dy: 12)
        let width = min(Self.preferredWidth, inset.width)
        frame = CGRect(x: inset.maxX - width, y: inset.minY, width: width, height: inset.height)
        fieldAtTop = false
    }

    func fittingHeight(_ desired: CGFloat) -> CGRect {
        let height = min(frame.height, desired)
        return CGRect(x: frame.minX, y: fieldAtTop ? frame.maxY - height : frame.minY,
                      width: frame.width, height: height)
    }
}

/// Detects a clean double-tap of the Option key without mixing shortcut chords or character input.
public struct OptionTapDetector: Sendable {
    private let maxTapDuration: TimeInterval
    private let maxDoubleTapInterval: TimeInterval
    private var isOptionDown = false
    private var contaminated = false
    private var currentPressStart: TimeInterval?
    private var lastCleanTapUpTimestamp: TimeInterval?

    public init(maxTapDuration: TimeInterval = 0.28, maxDoubleTapInterval: TimeInterval = 0.32) {
        self.maxTapDuration = maxTapDuration
        self.maxDoubleTapInterval = maxDoubleTapInterval
    }

    public mutating func recordNonModifierEvent() {
        contaminated = true
        currentPressStart = nil
        lastCleanTapUpTimestamp = nil
    }

    public mutating func reset() {
        isOptionDown = false
        contaminated = false
        currentPressStart = nil
        lastCleanTapUpTimestamp = nil
    }

    public mutating func handleFlagsChanged(_ flags: NSEvent.ModifierFlags, timestamp: TimeInterval) -> Bool {
        let relevant = flags.intersection([.option, .command, .control, .shift])

        if relevant.contains(.command) || relevant.contains(.control) || relevant.contains(.shift) {
            isOptionDown = false
            contaminated = true
            currentPressStart = nil
            lastCleanTapUpTimestamp = nil
            return false
        }

        if relevant == .option {
            if !contaminated && !isOptionDown {
                isOptionDown = true
                currentPressStart = timestamp
            }
            return false
        }

        // All relevant modifiers released
        defer {
            isOptionDown = false
            contaminated = false
            currentPressStart = nil
        }

        guard isOptionDown, !contaminated, let pressStart = currentPressStart else {
            lastCleanTapUpTimestamp = nil
            return false
        }

        let duration = timestamp - pressStart
        guard duration >= 0, duration <= maxTapDuration else {
            lastCleanTapUpTimestamp = nil
            return false
        }

        if let previousUp = lastCleanTapUpTimestamp,
           timestamp - previousUp >= 0,
           timestamp - previousUp <= maxDoubleTapInterval {
            reset()
            return true
        }

        lastCleanTapUpTimestamp = timestamp
        return false
    }
}
