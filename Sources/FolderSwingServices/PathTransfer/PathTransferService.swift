import CoreGraphics
import FolderSwingDomain
import Foundation

public protocol PathTransferEventSending: Sendable {
    func sendKeyCombo(keyCode: CGKeyCode, modifiers: CGEventFlags, to pid: pid_t) async throws
    func sendText(_ text: String, to pid: pid_t) async throws
    func sendKey(keyCode: CGKeyCode, to pid: pid_t) async throws
}

public protocol PathValidating: Sendable {
    func directoryExists(at url: URL) -> Bool
}

public protocol PathTransferSleeping: Sendable {
    func sleep() async
}

public struct FileSystemPathValidator: PathValidating {
    public init() {}

    public func directoryExists(at url: URL) -> Bool {
        var isDirectory = ObjCBool(false)
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) && isDirectory.boolValue
    }
}

public struct TaskPathTransferSleeper: PathTransferSleeping {
    private let nanoseconds: UInt64

    public init(milliseconds: UInt64 = 120) {
        nanoseconds = milliseconds * 1_000_000
    }

    public func sleep() async {
        try? await Task.sleep(nanoseconds: nanoseconds)
    }
}

public struct CGEventPathTransferEventSender: PathTransferEventSending {
    public init() {}

    public func sendKeyCombo(keyCode: CGKeyCode, modifiers: CGEventFlags, to pid: pid_t) async throws {
        try postKey(keyCode: keyCode, modifiers: modifiers, to: pid)
    }

    public func sendText(_ text: String, to pid: pid_t) async throws {
        guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
        else {
            throw FolderSwingError.pathApplyFailed(.injectionFailed)
        }

        keyDown.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16))
        keyUp.keyboardSetUnicodeString(stringLength: text.utf16.count, unicodeString: Array(text.utf16))
        keyDown.postToPid(pid)
        keyUp.postToPid(pid)
    }

    public func sendKey(keyCode: CGKeyCode, to pid: pid_t) async throws {
        try postKey(keyCode: keyCode, modifiers: [], to: pid)
    }

    private func postKey(keyCode: CGKeyCode, modifiers: CGEventFlags, to pid: pid_t) throws {
        guard let keyDown = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false)
        else {
            throw FolderSwingError.pathApplyFailed(.injectionFailed)
        }

        keyDown.flags = modifiers
        keyUp.flags = modifiers
        keyDown.postToPid(pid)
        keyUp.postToPid(pid)
    }
}

public struct PathTransferService: PathTransferServing, Sendable {
    private enum KeyCode {
        static let g: CGKeyCode = 5
        static let `return`: CGKeyCode = 36
    }

    private let eventSender: any PathTransferEventSending
    private let validator: any PathValidating
    private let sleeper: any PathTransferSleeping

    public init(
        eventSender: any PathTransferEventSending = CGEventPathTransferEventSender(),
        validator: any PathValidating = FileSystemPathValidator(),
        sleeper: any PathTransferSleeping = TaskPathTransferSleeper()
    ) {
        self.eventSender = eventSender
        self.validator = validator
        self.sleeper = sleeper
    }

    public func applyDirectory(_ url: URL, to dialog: DialogContext) async throws {
        guard dialog.kind != .unknown else {
            throw FolderSwingError.pathApplyFailed(.unsupportedDialog)
        }

        guard validator.directoryExists(at: url) else {
            throw FolderSwingError.pathApplyFailed(.targetPathMissing)
        }

        let pid = dialog.ownerPID
        try await eventSender.sendKeyCombo(keyCode: KeyCode.g, modifiers: [.maskCommand, .maskShift], to: pid)
        await sleeper.sleep()
        try await eventSender.sendText(url.path, to: pid)
        await sleeper.sleep()
        try await eventSender.sendKey(keyCode: KeyCode.return, to: pid)
        await sleeper.sleep()
        try await eventSender.sendKey(keyCode: KeyCode.return, to: pid)
    }
}
