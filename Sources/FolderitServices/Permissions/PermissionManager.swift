import ApplicationServices
import Carbon
import FolderitDomain
import Foundation

public protocol AutomationPermissionChecking: Sendable {
    func canAutomateFinder() -> Bool
    func authorization() -> FinderAutomationAuthorization
}

extension AutomationPermissionChecking {
    public func authorization() -> FinderAutomationAuthorization {
        canAutomateFinder() ? .granted : .unavailable(nil)
    }
}

public enum FinderAutomationAuthorization: Equatable, Sendable {
    case granted
    case needsConsent
    case denied
    case finderNotRunning
    case unavailable(OSStatus?)

    init(appleEventStatus status: OSStatus) {
        switch status {
        case noErr: self = .granted
        case OSStatus(errAEEventWouldRequireUserConsent): self = .needsConsent
        case OSStatus(errAEEventNotPermitted): self = .denied
        case OSStatus(procNotFound): self = .finderNotRunning
        default: self = .unavailable(status)
        }
    }
}

public struct PermissionSnapshot: Equatable, Sendable {
    public let accessibilityGranted: Bool
    public let finderAutomation: FinderAutomationAuthorization

    public init(accessibilityGranted: Bool, finderAutomation: FinderAutomationAuthorization) {
        self.accessibilityGranted = accessibilityGranted
        self.finderAutomation = finderAutomation
    }

    public var state: PermissionState {
        switch (accessibilityGranted, finderAutomation == .granted) {
        case (true, true): .allGranted
        case (false, true): .accessibilityMissing
        case (true, false): .automationMissing
        case (false, false): .bothMissing
        }
    }
}

public enum PermissionKind: String, Equatable, Sendable {
    case accessibility
    case automation
}

public struct PermissionGuidance: Equatable, Sendable {
    public let kind: PermissionKind
    public let settingsButtonTitle: String
    public let settingsURLString: String
    public let settingsPathDescription: String
    public let promptDescription: String
    public let refreshActionTitle: String

    public init(
        kind: PermissionKind,
        settingsButtonTitle: String,
        settingsURLString: String,
        settingsPathDescription: String,
        promptDescription: String,
        refreshActionTitle: String = "刷新权限"
    ) {
        self.kind = kind
        self.settingsButtonTitle = settingsButtonTitle
        self.settingsURLString = settingsURLString
        self.settingsPathDescription = settingsPathDescription
        self.promptDescription = promptDescription
        self.refreshActionTitle = refreshActionTitle
    }
}

public enum PermissionGuidanceCatalog {
    public static let privacySettingsURL = "x-apple.systempreferences:com.apple.preference.security"

    public static var privacyPaneName: String {
        if #available(macOS 27, *) { return "隐私与安全" }
        return "隐私与安全性"
    }

    public static var accessibilityPaneName: String {
        if #available(macOS 27, *) { return "设备控制和数据访问" }
        return "辅助功能"
    }

    public static func guidance(for kind: PermissionKind) -> PermissionGuidance {
        switch kind {
        case .accessibility:
            PermissionGuidance(
                kind: .accessibility,
                settingsButtonTitle: "打开辅助功能设置",
                settingsURLString: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
                settingsPathDescription: "系统设置 → \(privacyPaneName) → \(accessibilityPaneName)",
                promptDescription: "允许辅助功能访问后，可以识别文件对话框并切换目录。"
            )
        case .automation:
            PermissionGuidance(
                kind: .automation,
                settingsButtonTitle: "打开自动化设置",
                settingsURLString: privacySettingsURL + "?Privacy_Automation",
                settingsPathDescription: "系统设置 → \(privacyPaneName) → 自动化",
                promptDescription: "允许访问 Finder 后，可以自动定位到最近聚焦的目录。也可以直接使用浮窗搜索。"
            )
        }
    }

    public static func missingGuidance(for state: PermissionState) -> [PermissionGuidance] {
        switch state {
        case .allGranted:
            []
        case .accessibilityMissing:
            [guidance(for: .accessibility)]
        case .automationMissing:
            [guidance(for: .automation)]
        case .bothMissing:
            [guidance(for: .accessibility), guidance(for: .automation)]
        }
    }

    public static var allGuidance: [PermissionGuidance] {
        [guidance(for: .accessibility), guidance(for: .automation)]
    }
}

public struct FinderAutomationPermissionChecker: AutomationPermissionChecking {
    public init() {}

    public func canAutomateFinder() -> Bool {
        authorization() == .granted
    }

    public func authorization() -> FinderAutomationAuthorization {
        Self.systemAuthorization(askUserIfNeeded: false)
    }

    fileprivate static func systemAuthorization(askUserIfNeeded: Bool) -> FinderAutomationAuthorization {
        let bundleIDData = Data("com.apple.finder".utf8)
        var descriptor = AEAddressDesc()
        let creationStatus: OSStatus = bundleIDData.withUnsafeBytes { bytes in
            guard let baseAddress = bytes.baseAddress else {
                return OSStatus(paramErr)
            }

            return OSStatus(
                AECreateDesc(
                    DescType(typeApplicationBundleID),
                    baseAddress,
                    bundleIDData.count,
                    &descriptor
                )
            )
        }

        guard creationStatus == noErr else {
            return .unavailable(creationStatus)
        }

        defer { AEDisposeDesc(&descriptor) }
        let status = AEDeterminePermissionToAutomateTarget(&descriptor, typeWildCard, typeWildCard, askUserIfNeeded)
        return FinderAutomationAuthorization(appleEventStatus: status)
    }
}

public final class PermissionManager: PermissionManaging {
    private let automationChecker: any AutomationPermissionChecking
    // The Apple Events API can wait for a system consent dialog to close.
    private let automationQueue = DispatchQueue(label: "Folderit.FinderPermission", qos: .userInitiated)

    public init(automationChecker: any AutomationPermissionChecking = FinderAutomationPermissionChecker()) {
        self.automationChecker = automationChecker
    }

    public func refreshStatus() async -> PermissionState {
        await inspect().state
    }

    public func inspect() async -> PermissionSnapshot {
        await withCheckedContinuation { continuation in
            automationQueue.async { [automationChecker] in
                let finderAutomation = automationChecker.authorization()
                continuation.resume(
                    returning: PermissionSnapshot(accessibilityGranted: AXIsProcessTrusted(), finderAutomation: finderAutomation)
                )
            }
        }
    }

    @MainActor
    public func requestAccessibilityPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    public func requestAutomationPrompt() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            automationQueue.async {
                _ = FinderAutomationPermissionChecker.systemAuthorization(askUserIfNeeded: true)
                continuation.resume()
            }
        }
    }

    public func canUseAutomation() -> Bool {
        automationChecker.canAutomateFinder()
    }
}
