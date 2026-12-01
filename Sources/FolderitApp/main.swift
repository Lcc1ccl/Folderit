import AppKit
import FolderitServices

if CommandLine.arguments.dropFirst().elementsEqual(["--print-info-plist"]) {
    let data = try PropertyListSerialization.data(fromPropertyList: ManagedAppBundleDescriptor.infoPlist(),
                                                   format: .xml, options: 0)
    FileHandle.standardOutput.write(data)
    exit(0)
}
if CommandLine.arguments.dropFirst().first == TrialPanel.argument {
    guard CommandLine.arguments.count == 3, let parent = pid_t(CommandLine.arguments[2]) else { exit(64) }
    TrialPanel.run(parent: parent)
}
do {
    if try AppRuntimeIdentity.relaunchBundledAppIfNeeded() { exit(0) }
} catch {
    FileHandle.standardError.write(Data("Folderit 无法启动开发版。\(error.localizedDescription)\n".utf8))
    exit(1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
