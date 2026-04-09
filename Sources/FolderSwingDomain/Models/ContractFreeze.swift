import Foundation

public enum PermissionState: String, Codable, Equatable, Sendable {
    case allGranted
    case accessibilityMissing
    case automationMissing
    case bothMissing

    public var accessibilityGranted: Bool {
        switch self {
        case .allGranted, .automationMissing:
            true
        case .accessibilityMissing, .bothMissing:
            false
        }
    }

    public var automationGranted: Bool {
        switch self {
        case .allGranted, .accessibilityMissing:
            true
        case .automationMissing, .bothMissing:
            false
        }
    }
}

public enum OverlayDegradeReason: String, Codable, Equatable, Sendable {
    case permissionsMissing
    case unsupportedDialog
    case noCandidateItems
    case windowUnavailable
    case overlayUnavailable
}

public struct OverlayEligibility: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Equatable, Sendable {
        case eligible
        case degraded
        case blocked
    }

    public let status: Status
    public let permissionState: PermissionState
    public let reason: OverlayDegradeReason?

    public init(status: Status, permissionState: PermissionState, reason: OverlayDegradeReason? = nil) {
        self.status = status
        self.permissionState = permissionState
        self.reason = reason
    }

    public static func evaluate(permissionState: PermissionState, dialog: DialogContext?) -> OverlayEligibility {
        guard let dialog else {
            return OverlayEligibility(status: .blocked, permissionState: permissionState, reason: .windowUnavailable)
        }

        guard permissionState.accessibilityGranted else {
            return OverlayEligibility(status: .blocked, permissionState: permissionState, reason: .permissionsMissing)
        }

        guard dialog.kind != .unknown else {
            return OverlayEligibility(status: .degraded, permissionState: permissionState, reason: .unsupportedDialog)
        }

        guard permissionState.automationGranted else {
            return OverlayEligibility(status: .degraded, permissionState: permissionState, reason: .permissionsMissing)
        }

        return OverlayEligibility(status: .eligible, permissionState: permissionState)
    }
}

public enum PathApplyFailureReason: String, Codable, Equatable, Sendable {
    case dialogUnavailable
    case unsupportedDialog
    case accessibilityUnavailable
    case automationUnavailable
    case injectionFailed
    case targetPathMissing
}

public struct PathApplyResult: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Equatable, Sendable {
        case applied
        case degraded
        case failed
    }

    public let status: Status
    public let reason: PathApplyFailureReason?

    public init(status: Status, reason: PathApplyFailureReason? = nil) {
        self.status = status
        self.reason = reason
    }

    public static let applied = PathApplyResult(status: .applied)

    public static func degraded(_ reason: PathApplyFailureReason) -> PathApplyResult {
        PathApplyResult(status: .degraded, reason: reason)
    }

    public static func failed(_ reason: PathApplyFailureReason) -> PathApplyResult {
        PathApplyResult(status: .failed, reason: reason)
    }
}

public enum DialogFlowStage: String, Codable, Equatable, Sendable {
    case idle
    case detected
    case eligible
    case shown
    case applied
    case dismissed
    case degraded
}

public enum DialogFlowEvent: String, Codable, Equatable, Sendable {
    case dialogDetected
    case eligibilityConfirmed
    case overlayShown
    case applySucceeded
    case dialogDismissed
    case degraded
}

public struct DialogFlowState: Codable, Equatable, Sendable {
    public let stage: DialogFlowStage
    public let reason: String?

    public init(stage: DialogFlowStage = .idle, reason: String? = nil) {
        self.stage = stage
        self.reason = reason
    }

    public func reducing(_ event: DialogFlowEvent, reason: String? = nil) -> DialogFlowState {
        switch (stage, event) {
        case (_, .dialogDetected):
            return DialogFlowState(stage: .detected, reason: reason)
        case (.detected, .eligibilityConfirmed), (.degraded, .eligibilityConfirmed):
            return DialogFlowState(stage: .eligible, reason: reason)
        case (.eligible, .overlayShown):
            return DialogFlowState(stage: .shown, reason: reason)
        case (.shown, .applySucceeded):
            return DialogFlowState(stage: .applied, reason: reason)
        case (.detected, .dialogDismissed), (.eligible, .dialogDismissed), (.shown, .dialogDismissed), (.applied, .dialogDismissed), (.degraded, .dialogDismissed):
            return DialogFlowState(stage: .dismissed, reason: reason)
        case (_, .degraded):
            return DialogFlowState(stage: .degraded, reason: reason)
        default:
            return self
        }
    }
}
