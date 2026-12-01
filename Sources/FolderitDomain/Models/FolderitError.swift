import Foundation

public enum FolderitError: Error, Equatable, Sendable {
    case permissionDenied(PermissionState)
    case unsupportedDialog
    case finderUnavailable
    case overlayUnavailable
    case pathApplyFailed(PathApplyFailureReason)
}

extension FolderitError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .pathApplyFailed(.targetPathMissing): "位置已不存在，请重新搜索"
        case .pathApplyFailed(.dialogUnavailable): "对话框已变化，请重新选择"
        case .unsupportedDialog, .pathApplyFailed(.unsupportedDialog): "此对话框不接受该项目"
        case .permissionDenied, .pathApplyFailed(.accessibilityUnavailable): "请在系统设置中允许 Folderit 使用辅助功能"
        case .finderUnavailable, .pathApplyFailed(.automationUnavailable): "无法读取 Finder 目录，可输入名称搜索"
        case .overlayUnavailable: "无法显示搜索框"
        case .pathApplyFailed(.fileSelectionRejected): "当前对话框未接受此文件，请选择符合要求的文件"
        case .pathApplyFailed(.injectionFailed): "未能确认目标位置，请检查对话框后重试"
        }
    }
}
