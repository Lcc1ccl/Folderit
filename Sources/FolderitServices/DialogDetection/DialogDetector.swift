import ApplicationServices
import Dispatch
import FolderitDomain
import Foundation

@MainActor
public final class DialogDetector: DialogDetecting {
    public var isApplyingPath: () -> Bool = { false }
    public var onDialogChanged: ((DialogContext?) -> Void)?

    private let frontAppMonitor: FrontAppMonitor
    private let snapshotProvider: any WindowSnapshotProviding
    private let inspector: any AXDialogInspecting
    private let logger: Log
    private var timer: Timer?
    private var currentDialog: DialogContext?
    private var firstMissingObservation: ContinuousClock.Instant?
    private var fastPollingDeadline: Date?
    private var activePollingInterval: TimeInterval = 0.5
    private var isPolling = false
    private let windowTracker = AXDialogWindowTracker()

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
        firstMissingObservation = nil
        windowTracker.stop()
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
        guard !isPolling else { return }
        isPolling = true
        defer { isPolling = false }

        let frontmostApp = frontAppMonitor.currentApp
        let snapshots = snapshotProvider.snapshots(frontmostPID: frontmostApp?.processID)
        let observed = Self.firstDialog(in: snapshots) {
            inspector.inspect(snapshot: $0, frontmostApp: frontmostApp)
        }
        let candidate = Self.stabilized(candidate: observed, previous: currentDialog)
        // AppKit can briefly withhold the focused AX node when its Go to Folder
        // sheet closes. Keep only the existing session across that transition.
        // PathTransferService still checks the exact focused panel before every input.
        if candidate == nil, let currentDialog, isApplyingPath(),
           Self.canBridgeAXTransition(dialog: currentDialog, foregroundPID: frontmostApp?.processID,
                                      snapshots: snapshots) {
            let now = ContinuousClock.now
            let start = firstMissingObservation ?? now
            firstMissingObservation = start
            if start.duration(to: now) < .milliseconds(300) {
                if activePollingInterval > 0.1 {
                    fastPollingDeadline = Date().addingTimeInterval(0.4)
                    setTimer(interval: 0.1)
                }
                return
            }
        }
        firstMissingObservation = nil

        if let fastPollingDeadline, Date() > fastPollingDeadline, activePollingInterval != 0.5 {
            self.fastPollingDeadline = nil
            setTimer(interval: 0.5)
        }

        guard candidate != currentDialog else {
            return
        }

        currentDialog = candidate
        windowTracker.track(dialog: candidate) { [weak self] in
            self?.poll()
        }

        Task {
            if let candidate {
                await logger.record(.info, "dialog_detected", metadata: [
                    "bundleID": candidate.appBundleID,
                    "dialogID": candidate.id,
                    "kind": candidate.kind.rawValue,
                    "title": candidate.title ?? "",
                    "role": candidate.accessibilityRole ?? "",
                    "subrole": candidate.accessibilitySubrole ?? "",
                ])
            } else {
                await logger.record(.info, "dialog_cleared")
            }
        }

        onDialogChanged?(candidate)
    }

    nonisolated static func canBridgeAXTransition(dialog: DialogContext, foregroundPID: pid_t?, snapshots: [WindowSnapshot]) -> Bool {
        foregroundPID == dialog.ownerPID && snapshots.contains {
            $0.isOnScreen && $0.ownerPID == dialog.ownerPID && $0.windowID == dialog.windowID
        }
    }

    static func firstDialog(in snapshots: [WindowSnapshot], inspecting: (WindowSnapshot) -> DialogContext?) -> DialogContext? {
        // AX reads are time-sensitive. Store the first match from a single
        // inspection, even if the window disappears immediately afterwards.
        for snapshot in snapshots.sorted(by: sortSnapshots) {
            if let match = inspecting(snapshot) { return match }
        }
        return nil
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
            kind: previous.kind,
            appBundleID: candidate.appBundleID,
            createdAt: previous.createdAt,
            title: candidate.title,
            accessibilityRole: candidate.accessibilityRole,
            accessibilitySubrole: candidate.accessibilitySubrole,
            allowedFileExtensions: candidate.allowedFileExtensions
        )
    }
}

@MainActor
private final class AXDialogWindowTracker {
    private final class CallbackBox: @unchecked Sendable {
        let trigger: @MainActor () -> Void
        init(trigger: @escaping @MainActor () -> Void) {
            self.trigger = trigger
        }
    }

    private var observer: AXObserver?
    private var runLoopSource: CFRunLoopSource?
    private var trackedPID: pid_t?
    private var trackedDialogID: String?
    private var callbackBox: CallbackBox?

    func track(dialog: DialogContext?, onEvent: @escaping @MainActor () -> Void) {
        guard let dialog else {
            stop()
            return
        }

        if trackedPID == dialog.ownerPID, trackedDialogID == dialog.id, observer != nil {
            return
        }

        stop()

        guard AXIsProcessTrusted() else { return }

        var createdObserver: AXObserver?
        let status = AXObserverCreate(dialog.ownerPID, { _, _, _, refcon in
            guard let refcon else { return }
            let box = Unmanaged<CallbackBox>.fromOpaque(refcon).takeUnretainedValue()
            if Thread.isMainThread {
                MainActor.assumeIsolated { box.trigger() }
            } else {
                DispatchQueue.main.async { box.trigger() }
            }
        }, &createdObserver)

        guard status == .success, let observer = createdObserver else { return }

        let box = CallbackBox(trigger: onEvent)
        let refcon = Unmanaged.passUnretained(box).toOpaque()
        let appElement = AXUIElementCreateApplication(dialog.ownerPID)
        AXObserverAddNotification(observer, appElement, kAXFocusedWindowChangedNotification as CFString, refcon)

        if let panel = StandardFilePanel.focused(pid: dialog.ownerPID) {
            var targets = [panel.root]
            if panel.window != panel.root {
                targets.append(panel.window)
            }
            let notifications = [
                kAXMovedNotification as CFString,
                kAXResizedNotification as CFString,
                kAXUIElementDestroyedNotification as CFString,
            ]
            for element in targets {
                for notification in notifications {
                    AXObserverAddNotification(observer, element, notification, refcon)
                }
            }
        }

        let source = AXObserverGetRunLoopSource(observer)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)

        self.observer = observer
        self.runLoopSource = source
        self.trackedPID = dialog.ownerPID
        self.trackedDialogID = dialog.id
        self.callbackBox = box
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        runLoopSource = nil
        observer = nil
        trackedPID = nil
        trackedDialogID = nil
        callbackBox = nil
    }
}
