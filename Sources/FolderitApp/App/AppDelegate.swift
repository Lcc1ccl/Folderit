import AppKit
import Carbon

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let bootstrap = AppBootstrap()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let event = NSAppleEventManager.shared().currentAppleEvent
        bootstrap.start(inBackground: Self.isBackgroundLaunch(event: event, arguments: CommandLine.arguments))
    }

    static func isBackgroundLaunch(event: NSAppleEventDescriptor?, arguments: [String]) -> Bool {
        arguments.dropFirst().contains("--background")
            || event?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        bootstrap.didBecomeActive()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        bootstrap.reopen()
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        bootstrap.stop()
    }
}
