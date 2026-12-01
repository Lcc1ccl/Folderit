// Drives the shipped search field while a known host has a real file panel open.
// swiftc Tests/Manual/OverlayInput.swift -o .build/OverlayInput
// .build/OverlayInput overlayPID hostPID query inspect|escape|apply [expectedResultName]
// apply requires an exact result name and sends Return only to Folderit.
import AppKit
import ApplicationServices

func stop(_ reason: String) -> Never {
    FileHandle.standardError.write(Data(("OverlayInput: " + reason + "\n").utf8))
    exit(1)
}

func attr(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
    return value
}

func elements(_ root: AXUIElement, depth: Int = 0) -> [AXUIElement] {
    guard depth < 15 else { return [] }
    return [root] + (attr(root, "AXChildren") as? [AXUIElement] ?? []).flatMap { elements($0, depth: depth + 1) }
}

func text(_ element: AXUIElement) -> [String] {
    ["AXValue", "AXTitle", "AXDescription"].compactMap { attr(element, $0) as? String }.filter { !$0.isEmpty }
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 4, let overlayPID = Int32(args[0]), let hostPID = Int32(args[1]),
      ["inspect", "escape", "apply"].contains(args[3]),
      args[3] != "apply" || args.count == 5 else {
    stop("Expected overlayPID hostPID query inspect|escape|apply [expectedResultName]")
}
let query = args[2]
let action = args[3]
let overlay = AXUIElementCreateApplication(overlayPID)
func checkHost() {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == hostPID else { stop("Host lost foreground") }
}
func sendKey(_ code: CGKeyCode, flags: CGEventFlags = [], text: String = "") {
    let units = Array(text.utf16)
    for down in [true, false] {
        checkHost()
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down) else {
            stop("Could not create a keyboard event")
        }
        // CGEvent can inherit modifiers from the current input state. In particular,
        // Command + virtual key 0 selects all instead of inserting the Unicode text.
        event.flags = flags
        if !units.isEmpty {
            event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        }
        event.postToPid(overlayPID)
    }
}
func waitFor(_ block: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
        if block() { return true }
        Thread.sleep(forTimeInterval: 0.08)
    }
    return false
}

checkHost()
var field: AXUIElement?
var searchWindow: AXUIElement?
guard waitFor({
    checkHost()
    for window in attr(overlay, "AXWindows") as? [AXUIElement] ?? [] {
        if let search = elements(window).first(where: { attr($0, "AXIdentifier") as? String == "Folderit.Search" }) {
            field = search
            searchWindow = window
            return true
        }
    }
    return false
}), let searchWindow, let field, let raw = attr(field, "AXFrame"), CFGetTypeID(raw) == AXValueGetTypeID() else {
    stop("Visible Folderit search field missing")
}
var rect = CGRect.zero
guard AXValueGetValue(raw as! AXValue, .cgRect, &rect), !rect.isEmpty else { stop("Could not read field geometry") }
let point = CGPoint(x: rect.midX, y: rect.midY)
func controls() -> [AXUIElement] { elements(searchWindow) }

func cursorTargetsSearch() -> Bool {
    var hit: AXUIElement?
    guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
          let hit else { return false }
    var pid: pid_t = 0
    guard AXUIElementGetPid(hit, &pid) == .success, pid == overlayPID else { return false }
    return CFEqual(hit, field) || attr(hit, "AXIdentifier") as? String == "Folderit.Search"
}

for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
    checkHost()
    if type != .leftMouseUp, !cursorTargetsSearch() { stop("Another window covers the search field") }
    guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else {
        stop("Could not create a mouse event")
    }
    event.flags = []
    event.post(tap: .cghidEventTap)
}
Thread.sleep(forTimeInterval: 0.15)
// A rejected selection preserves its query. Replace it through the real editor
// so the next selection exercises the same Clear → Search interaction as a user.
if let existing = attr(field, "AXValue") as? String, !existing.isEmpty {
    sendKey(0, flags: .maskCommand)
    sendKey(51)
    guard waitFor({ (attr(field, "AXValue") as? String ?? "").isEmpty }) else { stop("Search did not clear") }
}
if !query.isEmpty {
    guard query.utf16.count <= 32 else { stop("Use a fixture query of up to 32 UTF-16 code units") }
    sendKey(0, text: query)
}
guard waitFor({ (attr(field, "AXValue") as? String ?? "") == query }) else { stop("Field did not receive query") }

func selectedNames() -> [String] {
    guard let table = controls().first(where: { attr($0, "AXRole") as? String == "AXTable" }) else { return [] }
    return (attr(table, "AXSelectedRows") as? [AXUIElement] ?? []).flatMap { elements($0).flatMap(text) }
}
if action == "apply" {
    let expected = args[4]
    guard waitFor({ selectedNames().contains(expected) }) else {
        stop("Selected result did not match \(expected). Visible labels: \(controls().flatMap(text))")
    }
} else {
    Thread.sleep(forTimeInterval: 0.45)
}
print("query=\(query) labels=\(controls().flatMap(text)) selected=\(selectedNames())")
if action != "inspect" {
    let key: CGKeyCode = action == "escape" ? 53 : 36
    sendKey(key)
    Thread.sleep(forTimeInterval: 0.2)
    checkHost()
}
