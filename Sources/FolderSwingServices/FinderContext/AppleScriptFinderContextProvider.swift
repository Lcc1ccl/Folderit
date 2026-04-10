import Foundation
import FolderSwingDomain

public protocol AppleScriptExecuting: Sendable {
    func execute(script: String) throws -> String
}

public struct ProcessAppleScriptExecutor: AppleScriptExecuting {
    public init() {}

    public func execute(script: String) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        try process.run()
        process.waitUntilExit()

        let outputData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errorData = stderr.fileHandleForReading.readDataToEndOfFile()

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
                let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                guard parts.count >= 2 else { return nil }

                let rawTitle = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let rawPath = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !rawTitle.isEmpty, !rawPath.isEmpty else { return nil }

                let rawWindowKey = parts.count >= 3 ? parts[2].trimmingCharacters(in: .whitespacesAndNewlines) : ""
                let sourceWindowKey = rawWindowKey.isEmpty ? nil : rawWindowKey

                return FinderContextItem(
                    title: rawTitle,
                    path: rawPath,
                    activatedAt: timestamp,
                    sourceWindowKey: sourceWindowKey
                )
            }
    }

    public static let defaultScript = """
    tell application "Finder"
        if not (exists Finder window 1) then
            return ""
        end if

        set outputLines to {}
        repeat with currentWindow in Finder windows
            try
                set targetAlias to (target of currentWindow as alias)
                set posixPath to POSIX path of targetAlias
                set windowName to name of currentWindow
                set windowID to id of currentWindow as text
                set end of outputLines to windowName & tab & posixPath & tab & windowID
            end try
        end repeat

        return outputLines as text
    end tell
    """
}
