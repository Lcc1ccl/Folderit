import FolderSwingDomain
import Foundation

public actor FinderContextCache {
    private var items: [FinderContextItem]

    public init(items: [FinderContextItem] = []) {
        self.items = items
    }

    public func replace(with items: [FinderContextItem]) {
        self.items = items
    }

    public func latest() -> FinderContextItem? {
        items.first
    }

    public func all() -> [FinderContextItem] {
        items
    }
}
