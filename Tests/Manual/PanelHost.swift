// Run as a separate app bundle in a logged-in macOS session. Observations come from
// the host panel API, independently of Folderit's detector and navigation logs.
import AppKit
import UniformTypeIdentifiers

let args = Array(CommandLine.arguments.dropFirst())
guard args.count == 2, ["open", "save", "directory", "png"].contains(args[0]) else {
    fatalError("Expected open|save|directory|png and a starting directory")
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let window = NSWindow(contentRect: NSRect(x: 190, y: 220, width: 740, height: 490),
                      styleMask: [.titled, .closable], backing: .buffered, defer: false)
window.title = "Folderit Panel Host"
window.makeKeyAndOrderFront(nil)
app.activate(ignoringOtherApps: true)
let panel: NSSavePanel
if args[0] == "save" {
    panel = NSSavePanel()
    panel.nameFieldStringValue = "验收 draft.txt"
} else {
    let open = NSOpenPanel()
    open.canChooseDirectories = args[0] == "directory"
    open.canChooseFiles = args[0] != "directory"
    if args[0] == "png" { open.allowedContentTypes = [.png] }
    panel = open
}
panel.directoryURL = URL(fileURLWithPath: args[1], isDirectory: true)
panel.beginSheetModal(for: window) { response in
    print("completed=\(response.rawValue)")
    fflush(stdout)
    exit(0)
}
var previous = ""
let start = ContinuousClock.now
let timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
    MainActor.assumeIsolated {
        let observed = [
            "directory": panel.directoryURL?.path ?? "",
            "selection": (panel as? NSOpenPanel)?.urls.map(\.path).joined(separator: "\n") ?? "",
            "name": args[0] == "save" ? panel.nameFieldStringValue : "",
            "frontmost": NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: observed, options: [.sortedKeys, .withoutEscapingSlashes]),
              let line = String(data: data, encoding: .utf8), previous != line else { return }
        print(start.duration(to: .now), line)
        fflush(stdout)
        previous = line
    }
}
app.run()
