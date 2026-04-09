import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let bootstrap = AppBootstrap()

    func applicationDidFinishLaunching(_ notification: Notification) {
        bootstrap.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        bootstrap.stop()
    }
}
