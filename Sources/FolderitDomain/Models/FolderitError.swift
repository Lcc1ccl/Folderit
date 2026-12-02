import Foundation

public enum FolderitError: Error, Equatable, Sendable {
    case permissionDenied(PermissionState)
    case unsupportedDialog
    case finderUnavailable
    case overlayUnavailable
    case pathApplyFailed(PathApplyFailureReason)
}

extension FolderitError: LocalizedError {
    public var errorDescription: String? { message(in: .current) }

    package func message(in language: FolderitLanguage) -> String {
        switch self {
        case .pathApplyFailed(.targetPathMissing): language.text("error.targetPathMissing")
        case .pathApplyFailed(.dialogUnavailable): language.text("error.dialogChanged")
        case .unsupportedDialog, .pathApplyFailed(.unsupportedDialog): language.text("error.unsupportedDialog")
        case .permissionDenied, .pathApplyFailed(.accessibilityUnavailable): language.text("error.accessibilityDenied")
        case .finderUnavailable, .pathApplyFailed(.automationUnavailable): language.text("error.finderUnavailable")
        case .overlayUnavailable: language.text("error.overlayUnavailable")
        case .pathApplyFailed(.fileSelectionRejected): language.text("error.fileRejected")
        case .pathApplyFailed(.injectionFailed): language.text("error.locationUnverified")
        }
    }
}
