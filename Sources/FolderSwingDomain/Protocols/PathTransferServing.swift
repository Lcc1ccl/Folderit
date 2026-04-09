import Foundation

public protocol PathTransferServing: Sendable {
    func applyDirectory(_ url: URL, to dialog: DialogContext) async throws
}
