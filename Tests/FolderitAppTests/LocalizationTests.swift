import FolderitDomain
import Foundation
import Testing

@testable import FolderitApp

struct LocalizationTests {
    @Test func systemLanguageUsesPreferenceOrderAndEnglishFallback() {
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["fr-CA", "ko-KR", "en"]) == .korean)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["zh-CN", "en"]) == .simplifiedChinese)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["en-GB", "zh-Hans"]) == .english)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["fr", "ja-JP"]) == .japanese)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["es-419"]) == .spanish)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["pt-PT"]) == .portuguese)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["pt-BR"]) == .portuguese)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: ["zh-Hant", "nl"]) == .english)
        #expect(FolderitLanguage.system.resolved(preferredLanguages: []) == .english)
        #expect(FolderitLanguage.japanese.resolved(preferredLanguages: ["en"]) == .japanese)
    }

    @Test func languagePreferenceDefaultsToSystemAndSurvivesReopening() throws {
        let suite = "Folderit.Language.Tests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.language == .system)
        defaults.set("unsupported-language", forKey: FolderitLanguage.preferenceKey)
        #expect(preferences.language == .system)
        preferences.language = .portuguese
        let reopened = AppPreferences(defaults: try #require(UserDefaults(suiteName: suite)))
        #expect(reopened.language == .portuguese)
        reopened.language = .system
        #expect(preferences.language == .system)
    }

    @Test func everyLanguageLoadsAllMessagesAndFormatsNames() throws {
        let english = try table("Localizable", for: .english)
        #expect(english["settings.language.system"] == "Follow System")
        #expect(FolderitLanguage.simplifiedChinese.text("settings.language.system") == "跟随系统")
        for language in FolderitLanguage.supported {
            let strings = try table("Localizable", for: language)
            #expect(Set(strings.keys) == Set(english.keys))
            #expect(strings.allSatisfy { !$0.value.isEmpty && $0.key != $0.value })
            let permission = language.text("settings.accessibilityHelp", "Privacy-123", "Device-456")
            #expect(permission.contains("Privacy-123") && permission.contains("Device-456"))
            let pin = language.text("search.pinFolder", "写真 %2$@")
            #expect(pin.contains("写真 %2$@"))
            let info = try table("InfoPlist", for: language)
            #expect(info["NSAppleEventsUsageDescription"]?.contains("Folderit") == true)
        }
    }

    @Test func integratedFeaturesHaveTranslatedMessagesAndFormatArguments() {
        let keys = ["settings.overlayPosition", "settings.vertical", "settings.horizontal", "settings.echo",
                    "settings.doubleOption", "settings.finderTypeSearch", "settings.finderTypeSearchHint",
                    "settings.glassTransparency", "settings.horizontalPlacement", "settings.leading", "settings.centered",
                    "settings.tab.navigation", "settings.tab.permissions", "settings.tab.about",
                    "settings.group.dialog", "settings.group.finder", "settings.group.overlay", "settings.openPermissions",
                    "guide.welcome", "app.description", "settings.about.authorAndProject", "settings.about.author",
                    "settings.about.license", "settings.about.links", "settings.about.releases", "settings.about.issues",
                    "search.section.currentDirectory", "search.section.otherLocations", "search.finderSelect",
                    "search.shortcutMove", "search.shortcutCollapse", "finder.inputPermission", "finder.contextChanged"]
        for language in FolderitLanguage.supported {
            for key in keys { #expect(language.text(key) != key) }
            #expect(language.text("search.echo", "Folder-123").contains("Folder-123"))
            let stage = language.text("guide.stepAccessibility", 2, "Step-456")
            #expect(stage.contains("2") && stage.contains("Step-456"))
            let update = language.text("settings.updateAvailable", "1.2.3", 42)
            #expect(update.contains("1.2.3") && update.contains("42"))
        }
    }

    private func table(_ name: String, for language: FolderitLanguage) throws -> [String: String] {
        let url = try #require(language.resourceBundle.url(forResource: name, withExtension: "strings"))
        let object = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        return try #require(object as? [String: String])
    }
}
