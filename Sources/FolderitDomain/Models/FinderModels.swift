import Foundation

public struct FinderContextItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let path: String
    public let activatedAt: Date
    public let sourceWindowKey: String?

    public init(id: UUID = UUID(), title: String, path: String, activatedAt: Date = .now, sourceWindowKey: String? = nil) {
        self.id = id
        self.title = title
        self.path = path
        self.activatedAt = activatedAt
        self.sourceWindowKey = sourceWindowKey
    }
}

public struct FavoriteItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var aliasName: String
    public var path: String
    public var bookmarkData: Data?
    public var orderIndex: Int
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        aliasName: String,
        path: String,
        bookmarkData: Data? = nil,
        orderIndex: Int,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.aliasName = aliasName
        self.path = path
        self.bookmarkData = bookmarkData
        self.orderIndex = orderIndex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum RecentSourceType: String, Codable, Equatable, Sendable {
    case finderContext
    case favorite
    case manual
}

public struct RecentItem: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var path: String
    public var title: String
    public var lastUsedAt: Date
    public var useCount: Int
    public var sourceType: RecentSourceType

    public init(
        id: UUID = UUID(),
        path: String,
        title: String,
        lastUsedAt: Date = .now,
        useCount: Int = 1,
        sourceType: RecentSourceType
    ) {
        self.id = id
        self.path = path
        self.title = title
        self.lastUsedAt = lastUsedAt
        self.useCount = useCount
        self.sourceType = sourceType
    }
}

public enum OverlayItemKind: String, Codable, Equatable, Sendable {
    case finderContext
    case favorite
    case recent
}

public struct OverlayItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let path: String
    public let kind: OverlayItemKind
    public let isDefault: Bool
    public let isFavorited: Bool

    public init(
        id: String,
        title: String,
        subtitle: String,
        path: String,
        kind: OverlayItemKind,
        isDefault: Bool,
        isFavorited: Bool? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.path = path
        self.kind = kind
        self.isDefault = isDefault
        self.isFavorited = isFavorited ?? (kind == .favorite)
    }
}
