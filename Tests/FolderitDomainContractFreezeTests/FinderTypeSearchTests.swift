import AppKit
import ApplicationServices
import Foundation
import Testing
@testable import FolderitServices

struct FinderTypeSearchTests {
    @Test func localRankingAndRefresh() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent(".build/FinderDirectoryIndexTests/\(UUID())", isDirectory: true)
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["a-Cafe.txt", "Cafe", "Café2.txt"] {
            try Data().write(to: root.appendingPathComponent(name))
        }
        try Data().write(to: nested.appendingPathComponent("Cafe"))

        let index = FinderDirectoryIndex(directory: root)
        #expect(try await index.matches("café").map(\.lastPathComponent) == ["Cafe", "Café2.txt", "a-Cafe.txt"])
        try FileManager.default.moveItem(at: root.appendingPathComponent("Cafe"), to: root.appendingPathComponent("cover"))
        #expect(try await index.matches("café").map(\.lastPathComponent) == ["Café2.txt", "a-Cafe.txt"])
        #expect(try await index.matches("cover").map(\.lastPathComponent) == ["cover"])
    }

    @Test func localItemsWinDeduplicationWithoutHidingSameNamedExternalResults() throws {
        let directory = URL(fileURLWithPath: "/Fixture/Design", isDirectory: true)
        let origin = try #require(FinderSearchLocation(lines: ["41", directory.absoluteString]))
        let local = directory.appendingPathComponent("封面.png")
        let other = directory.appendingPathComponent("Archive/封面.png")
        #expect(origin.contains(local))
        #expect(!origin.contains(other))
        #expect(!origin.contains(URL(fileURLWithPath: "/Fixture/Design-Other/封面.png")))
        #expect(origin != FinderSearchLocation(lines: ["42", directory.absoluteString]))
        let results = SearchOverlayResults(query: "封面", currentDirectory: [local, local], otherLocations: [other, local])
        #expect(results.rows == [.heading(.currentDirectory), .item(local), .heading(.otherLocations), .item(other)])
        #expect(results.firstMatch == local)
    }

    @Test @MainActor func finderShortcutsAndNavigationDoNotStartSearch() throws {
        func starts(_ text: String, key: UInt16, flags: NSEvent.ModifierFlags = [], repeats: Bool = false) throws -> Bool {
            let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: 0, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: repeats, keyCode: key))
            return FinderTypeSearch.startsSearch(event)
        }
        #expect(try starts("a", key: 0))
        #expect(try starts("A", key: 0, flags: .shift))
        #expect(try starts("封", key: 3))
        #expect(try !starts("", key: 0))
        #expect(try !starts("a", key: 0, flags: .command))
        #expect(try !starts("a", key: 0, flags: .control))
        #expect(try !starts("a", key: 0, repeats: true))
        #expect(try !starts(" ", key: 49))
        #expect(try !starts("\r", key: 36))
        #expect(try !starts("\u{1b}", key: 53))
        #expect(try !starts("\u{f700}", key: 126))
    }

    @Test func finderPlacementKeepsItsBarInTheBottomRight() throws {
        let screen = CGRect(x: -1280, y: 18, width: 1280, height: 760)
        let finder = CGRect(x: -1000, y: 60, width: 800, height: 540)
        let placement = try #require(SearchOverlayPlacement(finder: finder, screen: screen))
        let initial = placement.fittingHeight(44)
        let expanded = placement.fittingHeight(390)
        #expect(!placement.fieldAtTop)
        #expect(initial.maxX == finder.maxX - 12)
        #expect(initial.minY == finder.minY + 12)
        #expect(initial.origin == expanded.origin)
        #expect(finder.contains(expanded) && screen.contains(expanded))
        #expect(SearchOverlayPlacement(finder: finder.offsetBy(dx: 950, dy: 0), screen: screen) == nil)
    }

    @Test("Finder scrolls to an offscreen fixture and the native editor receives both raw keys once",
          .enabled(if: ProcessInfo.processInfo.environment["FOLDERIT_LIVE_FINDER_FIXTURE"] != nil))
    @MainActor func livePreviewAndFirstKey() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["FOLDERIT_LIVE_FINDER_FIXTURE"])
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let finder = try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
        let window = try #require(FinderBrowserWindow.read(pid: finder.processIdentifier, readFocus: true))
        try #require(window.title == directory.lastPathComponent)
        try #require(window.fileFocus != nil)
        #expect(window.stillFocusedForTyping())
        let item = directory.appendingPathComponent("File179.txt")
        try #require(FileManager.default.fileExists(atPath: item.path))
        let started = ContinuousClock.now
        let visible = try await Task.detached { try await window.scrollToItem(item) }.value
        #expect(window.frame.intersects(visible))
        print("Finder fixture AX reveal \(started.duration(to: .now))")

        let overlay = SearchOverlayController()
        defer { overlay.hide() }
        var queries: [String] = []
        overlay.onQueryChanged = { queries.append($0) }
        let frame = ScreenCoordinateNormalizer.appKitFrame(fromTopLeftFrame: window.frame)
        let receiver = FinderKeyFixture(overlay: overlay, frame: frame)
        let reference = Unmanaged.passUnretained(receiver).toOpaque()
        let createdTap = CGEvent.tapCreateForPid(pid: finder.processIdentifier, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue,
            callback: { _, type, event, context in
                guard type == .keyDown, let context, event.getIntegerValueField(.eventSourceUserData) == 0xF01D172 else {
                    return Unmanaged.passUnretained(event)
                }
                let receiver = Unmanaged<FinderKeyFixture>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { receiver.receive(event) }
                return nil
            }, userInfo: reference)
        let tap = try #require(createdTap)
        let source = try #require(CFMachPortCreateRunLoopSource(nil, tap, 0))
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        defer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFMachPortInvalidate(tap)
        }
        let firstKeyStart = ContinuousClock.now
        for code: CGKeyCode in [0, 11] {
            let key = try #require(CGEvent(keyboardEventSource: CGEventSource(stateID: .privateState),
                                           virtualKey: code, keyDown: true))
            key.flags = []
            key.setIntegerValueField(.eventSourceUserData, value: 0xF01D172)
            key.postToPid(finder.processIdentifier)
        }
        let deadline = ContinuousClock.now + .seconds(1)
        while receiver.received < 2, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        #expect(receiver.forwarded == [true, true])
        #expect(queries == ["a", "ab"])
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier == finder.processIdentifier)
        print("Finder fixture editor bring-up and two raw keys \(firstKeyStart.duration(to: .now))")
    }
}

@MainActor
private final class FinderKeyFixture {
    let overlay: SearchOverlayController
    let frame: CGRect
    var received = 0
    var forwarded: [Bool] = []

    init(overlay: SearchOverlayController, frame: CGRect) {
        self.overlay = overlay
        self.frame = frame
    }

    func receive(_ event: CGEvent) {
        received += 1
        guard let key = NSEvent(cgEvent: event) else { return }
        forwarded.append(received == 1 ? overlay.beginFinderSearch(frame: frame, firstKey: key) : overlay.forwardFinderKey(key))
    }
}
