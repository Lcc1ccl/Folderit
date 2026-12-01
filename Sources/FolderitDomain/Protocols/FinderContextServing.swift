import Foundation

public protocol FinderContextServing: Sendable {
    func refreshCurrentContext() async -> [FinderContextItem]
    func latestContext() async -> FinderContextItem?
}
