import AppKit
import Foundation

@MainActor
public final class FrontAppMonitor {
    public struct FrontmostApp: Equatable, Sendable {
        public let processID: pid_t
        public let bundleIdentifier: String
        public let localizedName: String?

        public init(processID: pid_t, bundleIdentifier: String, localizedName: String?) {
            self.processID = processID
            self.bundleIdentifier = bundleIdentifier
            self.localizedName = localizedName
        }
    }

    public var onFrontAppChanged: ((FrontmostApp?) -> Void)?
    public private(set) var currentApp: FrontmostApp?

    private var observer: NSObjectProtocol?

    public init() {}

    public func start() {
        guard observer == nil else { return }

        currentApp = Self.frontmostApp(from: NSWorkspace.shared.frontmostApplication)
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            let application = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let next = Self.frontmostApp(from: application)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.currentApp = next
                self.onFrontAppChanged?(next)
            }
        }
    }

    public func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
    }

    private nonisolated static func frontmostApp(from application: NSRunningApplication?) -> FrontmostApp? {
        guard let application, let bundleIdentifier = application.bundleIdentifier else {
            return nil
        }

        return FrontmostApp(
            processID: application.processIdentifier,
            bundleIdentifier: bundleIdentifier,
            localizedName: application.localizedName
        )
    }
}
