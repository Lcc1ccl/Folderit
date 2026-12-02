import AppKit
import FolderitDomain
import FolderitServices

if CommandLine.arguments.dropFirst().elementsEqual(["--print-info-plist"]) {
    let data = try PropertyListSerialization.data(fromPropertyList: ManagedAppBundleDescriptor.infoPlist(),
                                                   format: .xml, options: 0)
    FileHandle.standardOutput.write(data)
    exit(0)
}
if CommandLine.arguments.dropFirst().first == TrialPanel.argument {
    let arguments = CommandLine.arguments
    guard arguments.count == 4, let parent = pid_t(arguments[2]),
          let language = FolderitLanguage(rawValue: arguments[3]), language != .system else { exit(64) }
    TrialPanel.run(parent: parent, language: language)
}
do {
    if try AppRuntimeIdentity.relaunchBundledAppIfNeeded() { exit(0) }
} catch {
    let message = FolderitLanguage.current.text("error.devLaunch", error.localizedDescription)
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
