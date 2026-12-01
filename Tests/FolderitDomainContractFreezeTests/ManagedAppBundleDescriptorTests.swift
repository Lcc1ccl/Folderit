import Foundation
import Testing

@testable import FolderitServices

struct ManagedAppBundleDescriptorTests {
    @Test("Managed app bundle relaunch is skipped for bundled launches and explicit override")
    func relaunchDecisionHonorsBundleIdentityAndOverride() {
        let bundledURL = URL(fileURLWithPath: "/Users/example/Applications/Folderit.app")

        #expect(
            !ManagedAppBundleDescriptor.shouldRelaunchCurrentProcess(
                bundleURL: bundledURL,
                bundleIdentifier: ManagedAppBundleDescriptor.bundleIdentifier,
                environment: [:]
            )
        )

        #expect(
            !ManagedAppBundleDescriptor.shouldRelaunchCurrentProcess(
                bundleURL: URL(fileURLWithPath: "/tmp/FolderitApp"),
                bundleIdentifier: nil,
                environment: [ManagedAppBundleDescriptor.allowDirectExecutionEnvironmentKey: "1"]
            )
        )

        #expect(
            ManagedAppBundleDescriptor.shouldRelaunchCurrentProcess(
                bundleURL: URL(fileURLWithPath: "/tmp/FolderitApp"),
                bundleIdentifier: nil,
                environment: [:]
            )
        )
    }

    @Test("Managed app bundle metadata stays stable for TCC and Apple Events")
    func bundleMetadataCarriesStableIdentity() {
        let homeDirectory = URL(fileURLWithPath: "/Users/example", isDirectory: true)
        let stableBundleURL = ManagedAppBundleDescriptor.stableAppBundleURL(homeDirectory: homeDirectory)
        let infoPlist = ManagedAppBundleDescriptor.infoPlist()

        #expect(stableBundleURL.path == "/Users/example/Library/Application Support/Folderit/Development/Folderit.app")
        #expect(infoPlist["CFBundleIdentifier"] as? String == ManagedAppBundleDescriptor.bundleIdentifier)
        #expect(infoPlist["CFBundleExecutable"] as? String == ManagedAppBundleDescriptor.executableName)
        #expect(infoPlist["LSUIElement"] as? Bool == true)
        #expect(infoPlist["NSAppleEventsUsageDescription"] as? String == ManagedAppBundleDescriptor.appleEventsUsageDescription)
    }
}
