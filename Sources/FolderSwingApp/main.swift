import AppKit

if AppRuntimeIdentity.relaunchBundledAppIfNeeded() {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
