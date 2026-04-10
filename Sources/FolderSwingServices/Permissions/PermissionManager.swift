import ApplicationServices
import Carbon
import FolderSwingDomain
import Foundation

public protocol AutomationPermissionChecking: Sendable {
    func canAutomateFinder() -> Bool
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
