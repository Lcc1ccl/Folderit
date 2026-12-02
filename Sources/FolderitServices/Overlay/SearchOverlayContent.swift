import CoreGraphics
import Foundation

public enum SearchOverlayStatus: Equatable, Sendable {
    case prompt, noResults, searching, navigating, finderUnavailable
    case searchFailed(String), navigationFailed(String), recentsUnavailable(String)

    var message: String {
        switch self {
        case .prompt: "输入名称，搜索此 Mac 上的位置"
        case .noResults: "没有匹配项，试试更短的名称"
        case .searching: "正在搜索此 Mac…"
        case .navigating: "正在定位…"
        case .finderUnavailable: "无法读取 Finder 窗口，可输入名称搜索"
        case let .recentsUnavailable(reason): "无法读取最近目录。\(reason)"
        case let .searchFailed(message), let .navigationFailed(message): message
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
    case heading(String)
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

    public init(query: String, pinned: [URL], finder: [URL], recent: [URL], hits: [URL]) {
        self.query = query
        var seen = Set<String>()
        func distinct(_ urls: [URL]) -> [URL] {
            urls.filter { seen.insert($0.standardizedFileURL.path).inserted }
        }
        self.pinned = distinct(pinned)
        self.finder = distinct(finder.filter { query.isEmpty || $0.path.localizedCaseInsensitiveContains(query) })
        self.bottom = distinct(query.isEmpty ? recent : hits)
    }

    var rows: [SearchRow] {
        var rows = [SearchRow]()
        for (title, items) in [("已钉住", pinned), ("Finder 窗口", finder), (query.isEmpty ? "最近目录" : "搜索结果", bottom)] where !items.isEmpty {
            rows.append(.heading(title))
            rows.append(contentsOf: items.map(SearchRow.item))
        }
        return rows
    }

    /// Pins stay visible during a query. Return should initially target a match.
    public var firstMatch: URL? {
        pinned.first { query.isEmpty || $0.path.localizedCaseInsensitiveContains(query) } ?? finder.first ?? bottom.first
    }
}

public enum SearchOverlayPosition: String, Sendable {
    case vertical, horizontal
}

struct SearchOverlayPlacement {
    static let preferredWidth: CGFloat = 352
    let frame: CGRect
    let fieldAtTop: Bool

    /// Pick the edge using the available space rather than the result count. The search
    /// field stays under the pointer as typing changes the height of the list.
    init(dialog: CGRect, screen: CGRect, position: SearchOverlayPosition = .vertical,
         desiredHeight: CGFloat = .greatestFiniteMagnitude) {
        let gap: CGFloat = 5
        let minimumHeight: CGFloat = 150
        let width = min(Self.preferredWidth, screen.width)
        let x = min(max(dialog.minX, screen.minX), screen.maxX - width)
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

    func fittingHeight(_ desired: CGFloat) -> CGRect {
        let height = min(frame.height, desired)
        return CGRect(x: frame.minX, y: fieldAtTop ? frame.maxY - height : frame.minY,
                      width: frame.width, height: height)
    }
}
