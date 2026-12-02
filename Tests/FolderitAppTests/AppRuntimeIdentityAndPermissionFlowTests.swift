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

    @Test("Existing and new general preferences survive relaunch")
    func preferencesSurviveRelaunch() throws {
        let suite = "Folderit.Preferences.Tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = AppPreferences(defaults: defaults)
        #expect(!first.dismissedWelcome)
        #expect(first.automaticallyNavigate)
        #expect(first.showsMenuBarIcon)
        #expect(first.appearance == .system)
        #expect(first.searchOverlayPosition == .vertical)
        #expect(first.automaticallyCheckForUpdates)
        first.dismissedWelcome = true
        first.automaticallyNavigate = false
        first.showsMenuBarIcon = false
        first.appearance = .dark
        first.searchOverlayPosition = .horizontal
        first.automaticallyCheckForUpdates = false

        let reopened = AppPreferences(defaults: try #require(UserDefaults(suiteName: suite)))
        #expect(reopened.dismissedWelcome)
        #expect(!reopened.automaticallyNavigate)
        #expect(!reopened.showsMenuBarIcon)
        #expect(reopened.appearance == .dark)
        #expect(reopened.searchOverlayPosition == .horizontal)
        #expect(!reopened.automaticallyCheckForUpdates)
    }
}
