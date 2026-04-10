import ApplicationServices
import Carbon
import FolderSwingDomain
import Foundation

public protocol AutomationPermissionChecking: Sendable {
    func canAutomateFinder() -> Bool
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
        refreshActionTitle: String = "Refresh Permissions"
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
    public static func guidance(for kind: PermissionKind) -> PermissionGuidance {
        switch kind {
        case .accessibility:
            PermissionGuidance(
                kind: .accessibility,
                settingsButtonTitle: "Open Accessibility Settings",
                settingsURLString: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
                settingsPathDescription: "System Settings → Privacy & Security → Accessibility",
                promptDescription: "FolderSwing already requested Accessibility access so it can detect dialogs and send the folder-jump shortcut."
            )
        case .automation:
            PermissionGuidance(
                kind: .automation,
                settingsButtonTitle: "Open Privacy & Security",
                settingsURLString: "x-apple.systempreferences:com.apple.preference.security",
                settingsPathDescription: "System Settings → Privacy & Security → Automation",
                promptDescription: "FolderSwing already requested Finder Automation so it can read Finder's current folder as the default recommendation."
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
        guard var target = Self.makeFinderTargetDescriptor() else {
            return false
        }

        defer { AEDisposeDesc(&target) }
        let status = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false)
        return status == noErr
    }

    static func makeFinderTargetDescriptor() -> AEAddressDesc? {
        let bundleIDData = Data("com.apple.finder".utf8)
        var descriptor = AEAddressDesc()
        let status: OSStatus = bundleIDData.withUnsafeBytes { bytes in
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

        guard status == noErr else {
            return nil
        }

        return descriptor
    }
}

public final class PermissionManager: PermissionManaging {
    private let automationChecker: any AutomationPermissionChecking

    public init(automationChecker: any AutomationPermissionChecking = FinderAutomationPermissionChecker()) {
        self.automationChecker = automationChecker
    }

    public func refreshStatus() async -> PermissionState {
        let accessibilityGranted = AXIsProcessTrusted()
        let automationGranted = automationChecker.canAutomateFinder()

        switch (accessibilityGranted, automationGranted) {
        case (true, true):
            return .allGranted
        case (false, true):
            return .accessibilityMissing
        case (true, false):
            return .automationMissing
        case (false, false):
            return .bothMissing
        }
    }

    @MainActor
    public func requestAccessibilityPrompt() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    @MainActor
    public func requestAutomationPrompt() {
        guard var target = FinderAutomationPermissionChecker.makeFinderTargetDescriptor() else {
            return
        }

        defer { AEDisposeDesc(&target) }
        _ = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, true)
    }

    public func canUseAutomation() -> Bool {
        automationChecker.canAutomateFinder()
    }
}
