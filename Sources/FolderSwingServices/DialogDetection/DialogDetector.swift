import Dispatch
import FolderSwingDomain
import Foundation

@MainActor
public final class DialogDetector: DialogDetecting {
    public var onDialogChanged: ((DialogContext?) -> Void)?

    private let frontAppMonitor: FrontAppMonitor
    private let snapshotProvider: any WindowSnapshotProviding
    private let inspector: any AXDialogInspecting
    private let logger: Log
    private var timer: Timer?
    private var currentDialog: DialogContext?
    private var fastPollingDeadline: Date?
    private var activePollingInterval: TimeInterval = 0.5

    public init(
        frontAppMonitor: FrontAppMonitor,
        snapshotProvider: any WindowSnapshotProviding,
        inspector: any AXDialogInspecting,
        logger: Log
    ) {
        self.frontAppMonitor = frontAppMonitor
        self.snapshotProvider = snapshotProvider
        self.inspector = inspector
        self.logger = logger
    }

    public func start() {
        guard timer == nil else { return }

        frontAppMonitor.onFrontAppChanged = { [weak self] _ in
            self?.boostPollingForForegroundChange()
        }
        frontAppMonitor.start()
        setTimer(interval: 0.5)
        poll()
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        currentDialog = nil
        frontAppMonitor.stop()
        frontAppMonitor.onFrontAppChanged = nil
    }

    private func boostPollingForForegroundChange() {
        fastPollingDeadline = Date().addingTimeInterval(2)
        setTimer(interval: 0.1)
    }

    private func setTimer(interval: TimeInterval) {
        activePollingInterval = interval
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.poll()
            }
        }
    }

    private func poll() {
        let frontmostApp = frontAppMonitor.currentApp
        let candidate = Self.stabilized(
            candidate: snapshotProvider
            .snapshots(frontmostPID: frontmostApp?.processID)
            .sorted(by: Self.sortSnapshots)
            .compactMap { inspector.inspect(snapshot: $0, frontmostApp: frontmostApp) }
            .first,
            previous: currentDialog
        )

        if let fastPollingDeadline, Date() > fastPollingDeadline, activePollingInterval != 0.5 {
            self.fastPollingDeadline = nil
            setTimer(interval: 0.5)
        }

        guard candidate != currentDialog else {
            return
        }

        currentDialog = candidate

        Task {
            if let candidate {
                await logger.record(.info, "dialog_detected", metadata: [
                    "bundleID": candidate.appBundleID,
                    "dialogID": candidate.id,
                    "kind": candidate.kind.rawValue,
                ])
            } else {
                await logger.record(.info, "dialog_cleared")
            }
        }

        onDialogChanged?(candidate)
    }

    private static func sortSnapshots(lhs: WindowSnapshot, rhs: WindowSnapshot) -> Bool {
        if lhs.layer != rhs.layer {
            return lhs.layer < rhs.layer
        }
        if lhs.bounds.minY != rhs.bounds.minY {
            return lhs.bounds.minY < rhs.bounds.minY
        }
        return lhs.bounds.width * lhs.bounds.height > rhs.bounds.width * rhs.bounds.height
    }

    static func stabilized(candidate: DialogContext?, previous: DialogContext?) -> DialogContext? {
        guard let candidate else { return nil }
        guard let previous, previous.id == candidate.id else { return candidate }

        return DialogContext(
            id: candidate.id,
            ownerPID: candidate.ownerPID,
            windowID: candidate.windowID,
            frame: candidate.frame,
            kind: candidate.kind,
            appBundleID: candidate.appBundleID,
            createdAt: previous.createdAt,
            title: candidate.title
        )
    }
}
