import AppKit
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let bootstrap = AppBootstrap()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        let loginLaunch = event?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
        bootstrap.start(launchedAtLogin: loginLaunch)
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        bootstrap.refreshWhenActive()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        bootstrap.reopen()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        bootstrap.stop()
    }
}
