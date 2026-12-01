import CoreGraphics
import Foundation

public typealias DialogWindowID = UInt32

public enum DialogKind: String, Codable, Equatable, Sendable {
    case openPanel
    case savePanel
    case chooseDirectory
    case unknown
}

public struct DialogContext: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let ownerPID: Int32
    public let windowID: DialogWindowID
    public let frame: CGRect
    public let kind: DialogKind
    public let appBundleID: String
    public let createdAt: Date
    public let title: String?
    public let accessibilityRole: String?
    public let accessibilitySubrole: String?
    public let allowedFileExtensions: Set<String>?

    public init(
        id: String,
        ownerPID: Int32,
        windowID: DialogWindowID,
        frame: CGRect,
        kind: DialogKind,
        appBundleID: String,
        createdAt: Date = .now,
        title: String? = nil,
        accessibilityRole: String? = nil,
        accessibilitySubrole: String? = nil,
        allowedFileExtensions: Set<String>? = nil
    ) {
        self.id = id
        self.ownerPID = ownerPID
        self.windowID = windowID
        self.frame = frame
        self.kind = kind
        self.appBundleID = appBundleID
        self.createdAt = createdAt
        self.title = title
        self.accessibilityRole = accessibilityRole
        self.accessibilitySubrole = accessibilitySubrole
        self.allowedFileExtensions = allowedFileExtensions
    }
}
