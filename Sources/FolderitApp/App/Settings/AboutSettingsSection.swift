import FolderitDomain
import SwiftUI

enum FolderitAboutMetadata {
    static let authorName = "艾尔西西"
    static let authorHandle = "@Lcc1ccl"
    static let authorDisplay = "\(authorName) (\(authorHandle))"
    static let licenseName = "Apache License 2.0"

    static let authorURL = URL(string: "https://github.com/Lcc1ccl")!
    static let repositoryURL = URL(string: "https://github.com/Lcc1ccl/Folderit")!
    static let releasesURL = URL(string: "https://github.com/Lcc1ccl/Folderit/releases")!
    static let issuesURL = URL(string: "https://github.com/Lcc1ccl/Folderit/issues")!
    static let licenseURL = URL(string: "https://github.com/Lcc1ccl/Folderit/blob/main/LICENSE")!

    static var versionDisplayText: String? {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return nil
        }
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return build.map { "v\(version) (\($0))" } ?? "v\(version)"
    }
}

struct AboutSettingsSection: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void

    private var language: FolderitLanguage { state.language }
    private var canTry: Bool { state.permission?.accessibilityGranted == true }

    var body: some View {
        NativeSettingsForm {
            identitySection
            projectInfoSection
            linksSection
        }
    }

    private var identitySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 14) {
                    FolderitMark()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 4, x: 0, y: 2)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("Folderit")
                                .font(.title2.weight(.semibold))
                            if let versionText = FolderitAboutMetadata.versionDisplayText {
                                Text(versionText)
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .accessibilityIdentifier("settings.about.version")
                            }
                        }

                        Text(language.text("app.description"))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                HStack(spacing: 8) {
                    Button(language.text("menu.guide")) {
                        act(.openGuide)
                    }
                    .accessibilityIdentifier("settings.about.guide")

                    if canTry {
                        Button(language.text("settings.tryPanel")) {
                            act(.tryPanel)
                        }
                        .accessibilityIdentifier("settings.tryPanel")
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var projectInfoSection: some View {
        Section(language.text("settings.about.authorAndProject")) {
            LabeledContent(language.text("settings.about.author")) {
                Link(destination: FolderitAboutMetadata.authorURL) {
                    HStack(spacing: 4) {
                        Text(FolderitAboutMetadata.authorDisplay)
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.semibold))
                    }
                }
                .accessibilityIdentifier("settings.about.author")
            }

            LabeledContent(language.text("settings.about.license")) {
                Link(destination: FolderitAboutMetadata.licenseURL) {
                    HStack(spacing: 4) {
                        Text(FolderitAboutMetadata.licenseName)
                        Image(systemName: "arrow.up.right")
                            .font(.caption2.weight(.semibold))
                    }
                }
                .accessibilityIdentifier("settings.about.license")
            }
        }
    }

    private var linksSection: some View {
        Section(language.text("settings.about.links")) {
            linkRow(
                title: language.text("settings.projectHome"),
                subtitle: "github.com/Lcc1ccl/Folderit",
                destination: FolderitAboutMetadata.repositoryURL,
                identifier: "settings.about.project"
            )
            linkRow(
                title: language.text("settings.about.releases"),
                subtitle: "github.com/Lcc1ccl/Folderit/releases",
                destination: FolderitAboutMetadata.releasesURL,
                identifier: "settings.about.releases"
            )
            linkRow(
                title: language.text("settings.about.issues"),
                subtitle: "github.com/Lcc1ccl/Folderit/issues",
                destination: FolderitAboutMetadata.issuesURL,
                identifier: "settings.about.issues"
            )
        }
    }

    private func linkRow(
        title: String,
        subtitle: String,
        destination: URL,
        identifier: String
    ) -> some View {
        LabeledContent(title) {
            Link(destination: destination) {
                HStack(spacing: 4) {
                    Text(subtitle)
                    Image(systemName: "arrow.up.right")
                        .font(.caption2.weight(.semibold))
                }
            }
            .accessibilityIdentifier(identifier)
        }
    }
}
