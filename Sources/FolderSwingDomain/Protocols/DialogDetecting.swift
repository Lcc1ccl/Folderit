import Foundation

@MainActor
public protocol DialogDetecting: AnyObject {
    var onDialogChanged: ((DialogContext?) -> Void)? { get set }
    func start()
    func stop()
}
