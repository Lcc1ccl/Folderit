import AppKit
import ApplicationServices

/// Finder's window list includes inactive tabs at the end regardless of when
/// they were selected. Remember their window IDs as actual focus changes occur.
@MainActor
public final class FinderFocusMonitor {
    private let service: FinderContextService
    private var observer: AXObserver?
    private var pid: pid_t?
    private var lastID: CGWindowID?

    public init(service: FinderContextService) {
        self.service = service
    }

    public func update(enabled: Bool) {
        let finderPID = enabled ? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier : nil
        guard pid != finderPID else { return }
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        pid = nil
        lastID = nil
        guard let finderPID else { return }
        var created: AXObserver?
        guard AXObserverCreate(finderPID, { _, _, _, context in
            guard let context else { return }
            let monitor = Unmanaged<FinderFocusMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.captureFrontWindow() }
        }, &created) == .success, let created else { return }
        let app = AXUIElementCreateApplication(finderPID)
        let context = Unmanaged.passUnretained(self).toOpaque()
        let notifications = [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
                             kAXApplicationActivatedNotification, kAXFocusedUIElementChangedNotification]
        guard notifications.map({ AXObserverAddNotification(created, app, $0 as CFString, context) })
            .contains(.success) else { return }
        observer = created
        pid = finderPID
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        captureFrontWindow()
    }

    private func captureFrontWindow() {
        guard let pid, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return }
        let front = windows.first {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0
        }
        guard let id = front?[kCGWindowNumber as String] as? CGWindowID, lastID != id else { return }
        lastID = id
        Task { await service.recordFocus(windowID: String(id)) }
    }
}
