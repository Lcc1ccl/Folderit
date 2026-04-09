import Foundation

public protocol PermissionManaging: Sendable {
    func refreshStatus() async -> PermissionState
    @MainActor
    func requestAccessibilityPrompt()
    func canUseAutomation() -> Bool
}
