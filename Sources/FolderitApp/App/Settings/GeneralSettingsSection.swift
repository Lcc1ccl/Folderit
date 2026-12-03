import FolderitDomain
import SwiftUI

struct GeneralSettingsSection: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var language: FolderitLanguage { state.language }

    var body: some View {
        NativeSettingsForm {
            systemSection
            softwareUpdateSection
            aboutSection
        }
    }

    private var systemSection: some View {
        Section {
            Picker(
                language.text("settings.language"),
                selection: Binding(
                    get: { state.languageSelection },
                    set: { act(.setLanguage($0)) }
                )
            ) {
                ForEach(FolderitLanguage.allCases, id: \.self) { option in
                    Text(option.optionTitle(in: language)).tag(option)
                }
            }
            .accessibilityIdentifier("settings.language")

            VStack(alignment: .leading, spacing: 6) {
                Toggle(isOn: Binding(
                    get: { state.loginItemEnabled },
                    set: { act(.setLoginItem($0)) }
                )) {
                    HStack(spacing: 8) {
                        Text(language.text("settings.launchAtLogin"))
                        if state.loginItemRequiresApproval {
                            Text(language.text("settings.pending"))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityLabel(language.text("settings.launchAtLogin"))
                .accessibilityIdentifier("settings.loginItem")

                if state.loginItemRequiresApproval {
                    HStack(spacing: 8) {
                        Label(language.text("settings.loginApproval"), systemImage: "exclamationmark.triangle.fill")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .symbolRenderingMode(.multicolor)
                        Spacer(minLength: 0)
                        Button(language.text("settings.openLoginItems")) {
                            act(.openLoginItems)
                        }
                        .controlSize(.small)
                    }
                }

                if let detail = state.loginItemErrorDetail {
                    Label(language.text("settings.loginError", detail), systemImage: "exclamationmark.octagon.fill")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .symbolRenderingMode(.multicolor)
                }
            }

            Toggle(
                language.text("settings.menuBarIcon"),
                isOn: Binding(
                    get: { state.showsMenuBarIcon },
                    set: { act(.setMenuBarIcon($0)) }
                )
            )
            .accessibilityHint(language.text("settings.menuBarIconHint"))
            .accessibilityIdentifier("settings.menuBarIcon")
        } footer: {
            if !state.showsMenuBarIcon {
                Text(language.text("settings.menuBarIconDetail"))
            }
        }
    }

    private var softwareUpdateSection: some View {
        let update = state.softwareUpdate
        let canCheck = update != .unavailable

        return Section(language.text("settings.updates")) {
            Toggle(
                language.text("settings.autoUpdates"),
                isOn: Binding(
                    get: { state.automaticallyCheckForUpdates },
                    set: { act(.setAutomaticUpdateChecks($0)) }
                )
            )
            .disabled(!canCheck)
            .accessibilityIdentifier("settings.update.automatic")

            HStack(spacing: 10) {
                softwareUpdateFeedback
                Spacer(minLength: 8)
                Button(language.text("settings.checkUpdates")) {
                    act(.checkForUpdates)
                }
                .disabled(!canCheck || update.isInProgress)
                .accessibilityIdentifier("settings.update.check")

                if case .available = update {
                    Button(language.text("settings.installUpdate")) {
                        act(.installUpdate)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("settings.update.install")
                }
            }
        }
    }

    @ViewBuilder
    private var softwareUpdateFeedback: some View {
        let update = state.softwareUpdate
        let message: String? = switch update {
        case .unavailable: language.text("settings.updateUnavailable")
        case .idle: nil
        case .checking: language.text("settings.updateChecking")
        case .current: language.text("settings.updateCurrent")
        case .available(let version, let build): language.text("settings.updateAvailable", version, build)
        case .downloading: language.text("settings.updateDownloading")
        case .installing: language.text("settings.updateInstalling")
        case .failed(let reason): reason
        }

        if let message {
            HStack(spacing: 6) {
                if update.isInProgress && !reduceMotion {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                }
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings.update.status")
            }
        } else {
            Text(language.text("settings.updates"))
        }
    }

    private var aboutSection: some View {
        Section(language.text("settings.about")) {
            HStack(spacing: 12) {
                FolderitMark()
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 1) {
                    Text("Folderit")
                        .fontWeight(.medium)
                    if let versionText = Self.versionDisplayText {
                        Text(versionText)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .accessibilityIdentifier("settings.about.version")
                    }
                }

                Spacer(minLength: 8)

                Button(language.text("menu.guide")) {
                    act(.openGuide)
                }
                .accessibilityIdentifier("settings.about.guide")

                Link(
                    language.text("settings.projectHome"),
                    destination: URL(string: "https://github.com/Lcc1ccl/Folderit")!
                )
                .buttonStyle(.bordered)
                .accessibilityIdentifier("settings.about.project")
            }
        }
    }

    static var versionDisplayText: String? {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else {
            return nil
        }
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return build.map { "\(version) (\($0))" } ?? version
    }
}
