import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let bootstrap = AppBootstrap()

    func applicationDidFinishLaunching(_ notification: Notification) {
        bootstrap.start()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        bootstrap.refreshWhenActive()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { bootstrap.openSettings() }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        bootstrap.stop()
    }
}
