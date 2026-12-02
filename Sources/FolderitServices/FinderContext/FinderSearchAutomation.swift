import Foundation
import FolderitDomain

struct FinderSearchLocation: Equatable, Sendable {
    let windowID: Int
    let targetURL: String
    let directory: URL

    init?(lines: [String]) {
        guard lines.count >= 2, let id = Int(lines[0]), let url = URL(string: lines[1]), url.isFileURL else { return nil }
        windowID = id
        targetURL = lines[1]
        directory = url.standardizedFileURL
    }

    func contains(_ url: URL) -> Bool {
        url.isFileURL && url.standardizedFileURL.deletingLastPathComponent().path == directory.path
    }
}

enum FinderSearchError: LocalizedError {
    case contextChanged, automationUnavailable, itemNotVisible, selectionUnverified
    case automationFailed(String)

    var errorDescription: String? {
        switch self {
        case .contextChanged: FolderitLanguage.current.text("finder.contextChanged")
        case .automationUnavailable: FolderitLanguage.current.text("finder.automationUnavailable")
        case .itemNotVisible: FolderitLanguage.current.text("finder.itemNotVisible")
        case .selectionUnverified: FolderitLanguage.current.text("finder.selectionUnverified")
        case let .automationFailed(reason): FolderitLanguage.current.text("finder.automationFailed", reason)
        }
    }
}

actor FinderSearchAutomation {
    func location() throws -> FinderSearchLocation? {
        try FinderSearchLocation(lines: execute(Self.readScript))
    }

    func select(_ url: URL, from source: FinderSearchLocation, in window: FinderBrowserWindow) throws -> FinderSearchLocation {
        try Task.checkCancellation()
        guard let current = FinderBrowserWindow.read(pid: window.pid), window.sameFolderView(as: current) else {
            throw FinderSearchError.contextChanged
        }
        let parent = url.standardizedFileURL.deletingLastPathComponent().path
        let lines = try execute(Self.selectScript, arguments: [String(source.windowID), source.targetURL,
                                                              url.path, parent, source.contains(url) ? "local" : "other"])
        try Task.checkCancellation()
        guard !lines.isEmpty else { throw FinderSearchError.contextChanged }
        guard let final = FinderSearchLocation(lines: lines), final.windowID == source.windowID,
              final.directory.path == parent, lines.count == 3,
              let selection = URL(string: lines[2]), selection.isFileURL,
              selection.standardizedFileURL.path == url.standardizedFileURL.path else {
            throw FinderSearchError.selectionUnverified
        }
        return final
    }

    private func execute(_ script: String, arguments: [String] = []) throws -> [String] {
        try Task.checkCancellation()
        guard FinderAutomationPermissionChecker().canAutomateFinder() else { throw FinderSearchError.automationUnavailable }
        do {
            let output = try ProcessAppleScriptExecutor().execute(script: script, arguments: arguments)
            return output.split(whereSeparator: \.isNewline).map(String.init)
        } catch FinderAppleScriptError.executionFailed(let reason) {
            throw FinderSearchError.automationFailed(reason)
        }
    }

    static let readScript = """
    with timeout of 1 second
        tell application id "com.apple.finder"
            if not frontmost or (count Finder windows) is 0 then return ""
            set sourceID to id of front Finder window
            set sourceWindow to Finder window id sourceID
            set sourceItem to target of sourceWindow
            if class of sourceItem is not folder and class of sourceItem is not disk then return ""
            set sourceURL to URL of sourceItem
            if sourceURL is missing value then return ""
            return (sourceID as text) & linefeed & sourceURL
        end tell
    end timeout
    """

    static let selectScript = """
    on run argv
        set sourceID to (item 1 of argv) as integer
        set sourceURL to item 2 of argv
        set desiredItem to (POSIX file (item 3 of argv)) as alias
        set desiredFolder to (POSIX file (item 4 of argv)) as alias
        set staysInFolder to (item 5 of argv) is "local"
        with timeout of 1 second
            tell application id "com.apple.finder"
                if not frontmost or (count Finder windows) is 0 then return ""
                if id of front Finder window is not sourceID then return ""
                set sourceWindow to Finder window id sourceID
                if URL of target of sourceWindow is not sourceURL then return ""
                if not staysInFolder then set target of sourceWindow to desiredFolder
                if not frontmost or id of front Finder window is not sourceID then return ""
                set selection to {desiredItem}
                if not frontmost or id of front Finder window is not sourceID then return ""
                set outputLines to {(sourceID as text), URL of target of sourceWindow}
                repeat with selectedItem in (get selection)
                    set end of outputLines to URL of selectedItem
                end repeat
                set AppleScript's text item delimiters to linefeed
                return outputLines as text
            end tell
        end timeout
    end run
    """
}
