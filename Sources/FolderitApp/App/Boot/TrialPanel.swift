import AppKit

/// Run the trial in its own process. Folderit sees the exact same foreground
/// AppKit panel and Accessibility boundary it uses with another application.
@MainActor
enum TrialPanel {
    static let argument = "--try-panel"

    static func run(parent: pid_t) -> Never {
        guard parent > 1, getppid() == parent else { exit(0) }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        // A crash or force-quit of the menu utility should not leave a trial
        // behind as an independent app. Observe the parent which spawned us.
        let exitMonitor = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
        exitMonitor.setRegistrationHandler {
            if getppid() != parent { app.terminate(nil) }
        }
        exitMonitor.setEventHandler { app.terminate(nil) }
        exitMonitor.resume()

        let panel = NSOpenPanel()
        panel.title = "Folderit 试用"
        panel.message = "试试附着的搜索框。选择一个文件或点按取消，即可结束试用。"
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        DispatchQueue.main.async {
            panel.begin { _ in app.terminate(nil) }
            app.activate()
            if !app.isActive { panel.orderFrontRegardless() }
        }
        withExtendedLifetime(exitMonitor) { app.run() }
        exit(0)
    }
}
