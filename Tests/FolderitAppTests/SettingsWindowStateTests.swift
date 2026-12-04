import AppKit
import FolderitDomain
import FolderitServices
import SwiftUI
import Testing

@testable import FolderitApp

@MainActor
struct SettingsWindowStateTests {
    @Test func trialInstructionsMatchActualCapability() {
        let state = SettingsWindowState()
        #expect(state.trialMode == .setup)
        #expect(state.capabilityStatus == .checking)
        #expect(state.searchOverlayPosition == .vertical)

        for automation in [FinderAutomationAuthorization.needsConsent, .granted] {
            state.updatePermissions(PermissionSnapshot(accessibilityGranted: false, finderAutomation: automation))
            #expect(state.trialMode == .setup)
            #expect(state.capabilityStatus == .needsAccessibility)
        }

        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .needsConsent))
        #expect(state.trialMode == .search)
        #expect(state.capabilityStatus == .available(.finderUnavailable))
        state.updatePreferences(automaticNavigation: false, showsMenuBarIcon: true, appearance: .system,
                                searchOverlayPosition: .vertical)
        #expect(state.capabilityStatus == .available(.switchedOff))
        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .granted))
        #expect(state.trialMode == .search)
        #expect(state.capabilityStatus == .available(.switchedOff))
        state.updatePreferences(automaticNavigation: true, showsMenuBarIcon: true, appearance: .system,
                                searchOverlayPosition: .horizontal)
        #expect(state.searchOverlayPosition == .horizontal)
        #expect(state.trialMode == .navigation)
        #expect(state.capabilityStatus == .available(.enabled))
    }

    @Test func reopeningKeepsSystemSettingsRouteAfterRequestAndRevocation() {
        let state = SettingsWindowState()
        #expect(!state.usesAccessibilitySettings)
        state.followAccessibilityInstructions()
        #expect(state.showsHelp)
        state.present(.settings)
        #expect(!state.showsHelp)
        #expect(state.usesAccessibilitySettings)

        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .granted))
        state.updatePermissions(PermissionSnapshot(accessibilityGranted: false, finderAutomation: .granted))
        #expect(state.trialMode == .setup)
        #expect(state.capabilityStatus == .needsAccessibility)
        #expect(state.usesAccessibilitySettings)
    }

    @Test func periodicUpdatesDoNotMasqueradeAsAUserInitiatedCheck() {
        let state = SettingsWindowState()
        let permissions = PermissionSnapshot(accessibilityGranted: false, finderAutomation: .needsConsent)
        state.updatePermissions(permissions)
        #expect(state.refreshStatus == .idle)
        state.beginRefresh()
        #expect(state.refreshStatus == .refreshing)
        state.updatePermissions(permissions)
        #expect(state.refreshStatus == .checked)
    }

    @Test func toolbarSectionsRoundTripIdentifiersAndPreserveSelectionAcrossPresent() {
        #expect(SettingsSection.allCases == [.general, .navigation, .appearance, .permissions, .about])
        for section in SettingsSection.allCases {
            #expect(SettingsSection.from(toolbarIdentifier: section.toolbarIdentifier) == section)
            for language in FolderitLanguage.supported {
                #expect(!section.title(in: language).isEmpty)
            }
        }

        let state = SettingsWindowState()
        #expect(state.selectedSection == .general)
        state.selectSection(.about)
        #expect(state.selectedSection == .about)
        state.present(.settings)
        #expect(state.selectedSection == .about)
    }

    @Test func aboutMetadataExposesVerifiedAuthorAndProjectLinks() {
        #expect(FolderitAboutMetadata.authorName == "艾尔西西")
        #expect(FolderitAboutMetadata.authorHandle == "@Lcc1ccl")
        #expect(FolderitAboutMetadata.authorURL.absoluteString == "https://github.com/Lcc1ccl")
        #expect(FolderitAboutMetadata.repositoryURL.absoluteString == "https://github.com/Lcc1ccl/Folderit")
        #expect(FolderitAboutMetadata.releasesURL.absoluteString == "https://github.com/Lcc1ccl/Folderit/releases")
        #expect(FolderitAboutMetadata.issuesURL.absoluteString == "https://github.com/Lcc1ccl/Folderit/issues")
        #expect(FolderitAboutMetadata.licenseURL.absoluteString == "https://github.com/Lcc1ccl/Folderit/blob/main/LICENSE")
    }

    @Test func pictureRowSelectionWrapsInBothDirections() {
        let options = FolderitAppearance.allCases
        #expect(SettingsPictureRowSelection.wrapped(in: options, from: .system, offset: 1) == .light)
        #expect(SettingsPictureRowSelection.wrapped(in: options, from: .dark, offset: 1) == .system)
        #expect(SettingsPictureRowSelection.wrapped(in: options, from: .system, offset: -1) == .dark)
        #expect(SettingsPictureRowSelection.wrapped(in: [FolderitAppearance](), from: .system, offset: 1) == nil)
    }

    @Test func wideGuideFitsTheDisplayAfterRestoringAnOldWindowFrame() {
        let screen = CGRect(x: 0, y: 40, width: 1440, height: 860)
        let initialFrame = SettingsWindowController.onboardingFrame(in: screen, near: nil)
        #expect(initialFrame == CGRect(x: 160, y: 155, width: 1120, height: 630))

        let oldFrame = CGRect(x: 800, y: 240, width: 640, height: 568)
        let restored = SettingsWindowController.onboardingFrame(in: screen, near: oldFrame)
        #expect(restored == CGRect(x: 320, y: 178, width: 1120, height: 630))

        let smallerScreen = CGRect(x: -1024, y: 35, width: 1024, height: 595)
        #expect(SettingsWindowController.onboardingFrame(in: smallerScreen, near: oldFrame) == smallerScreen)
    }

    @Test func fitSettingsContentSizeKeepsTopEdgeAnchoredAndClampsHeight() {
        let window = NSWindow(
            contentRect: NSRect(x: 200, y: 300, width: SettingsMetrics.paneWidth, height: 420),
            styleMask: SettingsWindowController.styleMask(for: .settings),
            backing: .buffered,
            defer: false
        )
        let originalMaxY = window.frame.maxY

        SettingsWindowController.fitSettingsContentSize(
            width: SettingsMetrics.paneWidth,
            height: 360,
            on: window,
            animated: false
        )
        #expect(abs(window.frame.maxY - originalMaxY) < 0.5)
        let fitted = window.contentRect(forFrameRect: window.frame).size
        #expect(abs(fitted.width - SettingsMetrics.paneWidth) < 0.5)
        #expect(abs(fitted.height - 360) < 0.5)

        SettingsWindowController.fitSettingsContentSize(
            width: SettingsMetrics.paneWidth,
            height: 100,
            on: window,
            animated: false
        )
        let clampedMin = window.contentRect(forFrameRect: window.frame).size
        #expect(abs(clampedMin.height - SettingsMetrics.minSettingsHeight) < 0.5)

        SettingsWindowController.fitSettingsContentSize(
            width: SettingsMetrics.paneWidth,
            height: 999,
            on: window,
            animated: false
        )
        let clampedMax = window.contentRect(forFrameRect: window.frame).size
        #expect(abs(clampedMax.height - SettingsMetrics.maxSettingsHeight) < 0.5)
    }

    @Test func everySettingsTabMeasuresReasonableNativeFormHeight() throws {
        let state = SettingsWindowState()
        state.present(.settings)
        state.updatePermissions(PermissionSnapshot(accessibilityGranted: true, finderAutomation: .granted))

        var measuredHeights: [SettingsSection: CGFloat] = [:]
        for section in SettingsSection.allCases {
            state.selectSection(section)
            var reportedHeight: CGFloat?
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: SettingsMetrics.paneWidth, height: 600),
                styleMask: SettingsWindowController.styleMask(for: .settings),
                backing: .buffered,
                defer: false
            )
            let formHost = NSHostingView(
                rootView: SettingsContent(
                    state: state,
                    act: { _ in },
                    onPreferredContentHeight: { reportedHeight = $0 }
                )
            )
            window.contentView = formHost
            window.layoutIfNeeded()
            formHost.layoutSubtreeIfNeeded()
            let height = try #require(reportedHeight)
            measuredHeights[section] = height
            #expect(height >= 150 && height <= 640, "Section \(section) measured height \(height)")
        }

        if let navigationHeight = measuredHeights[.navigation], let permissionsHeight = measuredHeights[.permissions] {
            #expect(navigationHeight > permissionsHeight, "Navigation (\(navigationHeight)) should be taller than Permissions (\(permissionsHeight))")
        }
    }
}
