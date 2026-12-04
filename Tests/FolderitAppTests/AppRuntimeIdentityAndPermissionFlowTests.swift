import Carbon
import Foundation
import Testing

@testable import FolderitApp
@testable import FolderitDomain
@testable import FolderitServices

struct AppRuntimeIdentityAndPermissionFlowTests {
    #if DEBUG
    @Test("Bundled app launch strips preview-only environment while preserving relaunch marker")
    func bundledAppEnvironmentStripsPreviewFlag() {
        let environment = AppRuntimeIdentity.bundledAppEnvironment(from: [
            "FOLDERIT_PREVIEW_OVERLAY": "1",
            "CUSTOM_FLAG": "keep-me",
        ])

        #expect(environment["FOLDERIT_PREVIEW_OVERLAY"] == nil)
        #expect(environment["CUSTOM_FLAG"] == "keep-me")
        #expect(environment["FOLDERIT_RUNNING_FROM_STABLE_BUNDLE"] == "1")
    }

    @Test("Stable bundle runtime ignores preview overlay environment")
    func stableBundleRuntimeIgnoresPreviewOverlayEnvironment() {
        #expect(
            !AppRuntimeIdentity.shouldPreviewOverlay(environment: [
                "FOLDERIT_PREVIEW_OVERLAY": "1",
                "FOLDERIT_RUNNING_FROM_STABLE_BUNDLE": "1",
            ])
        )
    }

    @Test("Unbundled runtime still allows explicit preview overlay environment")
    func unbundledRuntimeStillAllowsPreviewOverlayEnvironment() {
        #expect(
            AppRuntimeIdentity.shouldPreviewOverlay(environment: [
                "FOLDERIT_PREVIEW_OVERLAY": "1",
            ])
        )
    }

    @Test("A packaged application ignores the preview flag when launched directly")
    func packagedApplicationIgnoresPreviewFlag() {
        let app = URL(fileURLWithPath: "/Applications/Folderit.app")
        #expect(!AppRuntimeIdentity.shouldPreviewOverlay(
            environment: ["FOLDERIT_PREVIEW_OVERLAY": "1"], bundleURL: app
        ))
    }
    #endif

    @Test("Manual, login, and installer launches have distinct window behavior")
    @MainActor func startupIntent() {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        let arguments = ["FolderitApp"]
        #expect(!AppDelegate.isBackgroundLaunch(event: event, arguments: arguments))
        #expect(AppDelegate.isBackgroundLaunch(event: event, arguments: arguments + ["--background"]))

        event.setParam(NSAppleEventDescriptor(boolean: true), forKeyword: AEKeyword(keyAELaunchedAsLogInItem))
        #expect(AppDelegate.isBackgroundLaunch(event: event, arguments: arguments))
    }

    @Test("Existing and new general preferences survive relaunch")
    func preferencesSurviveRelaunch() throws {
        let suite = "Folderit.Preferences.Tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = AppPreferences(defaults: defaults)
        #expect(!first.dismissedWelcome)
        #expect(first.automaticallyNavigate)
        #expect(first.showsAutoNavigationEcho)
        #expect(first.doubleTapOptionEnabled)
        #expect(first.finderTypeSearch)
        #expect(first.showsMenuBarIcon)
        #expect(first.appearance == .system)
        #expect(first.searchOverlayPosition == .vertical)
        #expect(abs(first.glassTransparency - 0.65) < 0.001)
        #expect(first.overlayHorizontalPlacement == .leading)
        #expect(first.automaticallyCheckForUpdates)
        first.dismissedWelcome = true
        first.automaticallyNavigate = false
        first.showsAutoNavigationEcho = false
        first.doubleTapOptionEnabled = false
        first.finderTypeSearch = false
        first.showsMenuBarIcon = false
        first.appearance = .dark
        first.searchOverlayPosition = .horizontal
        first.glassTransparency = 0.88
        first.overlayHorizontalPlacement = .centered
        first.automaticallyCheckForUpdates = false

        let reopened = AppPreferences(defaults: try #require(UserDefaults(suiteName: suite)))
        #expect(reopened.dismissedWelcome)
        #expect(!reopened.automaticallyNavigate)
        #expect(!reopened.showsAutoNavigationEcho)
        #expect(!reopened.doubleTapOptionEnabled)
        #expect(!reopened.finderTypeSearch)
        #expect(!reopened.showsMenuBarIcon)
        #expect(reopened.appearance == .dark)
        #expect(reopened.searchOverlayPosition == .horizontal)
        #expect(abs(reopened.glassTransparency - 0.88) < 0.001)
        #expect(reopened.overlayHorizontalPlacement == .centered)
        #expect(!reopened.automaticallyCheckForUpdates)
    }
}
