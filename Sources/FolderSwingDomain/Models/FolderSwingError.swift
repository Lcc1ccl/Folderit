import Foundation

public enum FolderSwingError: Error, Equatable, Sendable {
    case permissionDenied(PermissionState)
    case unsupportedDialog
    case finderUnavailable
    case overlayUnavailable
    case pathApplyFailed(PathApplyFailureReason)
}
