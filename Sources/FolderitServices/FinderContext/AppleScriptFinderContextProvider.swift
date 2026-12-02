import Foundation
import FolderitDomain

public protocol AppleScriptExecuting: Sendable {
    func execute(script: String) throws -> String
}

public struct ProcessAppleScriptExecutor: AppleScriptExecuting {
    public init() {}

    public func execute(script: String) throws -> String {
        try execute(script: script, arguments: [])
    }

    func execute(script: String, arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script, "--"] + arguments

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        let outputData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errorData = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let message = String(data: errorData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? "osascript_failed_\(process.terminationStatus)"
            throw FinderAppleScriptError.executionFailed(message)
        }

        return String(data: outputData, encoding: .utf8) ?? ""
    }
}

public enum FinderAppleScriptError: Error, Equatable, Sendable {
    case executionFailed(String)
}

public struct AppleScriptFinderContextProvider: FinderContextProviding {
    private let executor: any AppleScriptExecuting
    private let script: String
    private let now: @Sendable () -> Date

    public init(
        executor: any AppleScriptExecuting = ProcessAppleScriptExecutor(),
        script: String = Self.defaultScript,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.executor = executor
        self.script = script
        self.now = now
    }

    public func fetchCurrentContext() async throws -> [FinderContextItem] {
        let output = try executor.execute(script: script)
        return parse(output: output, timestamp: now())
    }

    private func parse(output: String, timestamp: Date) -> [FinderContextItem] {
        output
            .split(whereSeparator: \.isNewline)
            .compactMap { line in
                let parts = line.split(separator: "\t", maxSplits: 1)
                guard parts.count == 2,
                      let url = URL(string: String(parts[1])), url.isFileURL else { return nil }
                let path = url.standardizedFileURL.path

                return FinderContextItem(
                    title: url.lastPathComponent.isEmpty ? path : url.lastPathComponent,
                    path: path,
                    activatedAt: timestamp,
                    sourceWindowKey: String(parts[0])
                )
            }
    }

    public static let defaultScript = """
    if application "Finder" is not running then return ""
    with timeout of 2 seconds
      tell application "Finder"
        set outputLines to {}
        set windowIDs to id of every Finder window
        repeat with currentID in windowIDs
            try
                set windowID to contents of currentID
                set targetURL to URL of target of Finder window id windowID
                if targetURL is not missing value then set end of outputLines to (windowID as text) & tab & targetURL
            on error messageText number errorNumber
                -- Finder can close a window during enumeration. The next refresh observes it.
                if errorNumber is not -1728 then error messageText number errorNumber
            end try
        end repeat
        set AppleScript's text item delimiters to linefeed
        return outputLines as text
      end tell
    end timeout
    """
}
