import FolderitDomain
import FolderitServices
import SwiftUI

struct OnboardingGuide: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @State private var showsPermissions = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    private var language: FolderitLanguage { state.language }
    private var canTry: Bool { state.permission?.accessibilityGranted == true }
    private var isDark: Bool { colorScheme == .dark }
    private var canvas: Color {
        isDark ? Color(red: 0.08, green: 0.08, blue: 0.10) : Color(red: 0.97, green: 0.97, blue: 0.985)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if showsPermissions {
                    permissions
                } else {
                    welcome
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            footer
        }
        .background {
            canvas.overlay {
                RadialGradient(
                    colors: [Color(nsColor: FolderitPalette.accent).opacity(isDark ? 0.38 : 0.18), .clear],
                    center: UnitPoint(x: 0.14, y: 0.44), startRadius: 10, endRadius: 370
                )
            }
            .ignoresSafeArea()
        }
    }

    private var welcome: some View {
        HStack(spacing: 24) {
            welcomeCopy
                .padding(.horizontal, 12)
                .frame(minWidth: 160, idealWidth: 256, maxWidth: 256, alignment: .leading)
            SetupFlowDemo(playback: state.guidePlayback, language: language)
                .frame(maxWidth: 784)
                .layoutPriority(1)
        }
    }

    private var welcomeCopy: some View {
        VStack(alignment: .leading, spacing: 0) {
            FolderitMark()
                .frame(width: 74, height: 74)
                .accessibilityHidden(true)
                .padding(.bottom, 16)
            Text(language.text("guide.welcome"))
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
            Text("Folderit")
                .font(.system(size: 42, weight: .semibold))
                .tracking(-0.9)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 5)
            Text(language.text("app.description"))
                .font(.system(size: 15))
                .foregroundStyle(.secondary)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 224, alignment: .leading)
                .padding(.top, 14)
        }
        .multilineTextAlignment(.leading)
    }

    private var permissions: some View {
        let mode = state.trialMode
        return VStack(spacing: 24) {
            SetupMasthead(title: mode.title(in: language), detail: mode.detail(in: language))
            OnboardingPermissionSection(state: state, act: act)
                .frame(maxWidth: 500)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button {
                act(.openSettings)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(",", modifiers: .command)
            .help(language.text("window.settings"))
            .accessibilityLabel(language.text("window.settings"))
            .accessibilityHint(language.text("settings.openSettingsHelp"))
            .accessibilityIdentifier("settings.openSettings")

            if showsPermissions {
                Button {
                    showsPermissions = false
                } label: {
                    Label(language.text("guide.back"), systemImage: "chevron.backward")
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("guide.back")
            }

            Spacer(minLength: 4)

            Button {
                act(.close)
            } label: {
                Text(language.text(canTry ? "settings.done" : "settings.setUpLater"))
                    .padding(.horizontal, 4)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("settings.close")

            if !showsPermissions || canTry {
                Button(language.text(showsPermissions ? "settings.tryPanel" : "guide.continue")) {
                    if showsPermissions {
                        act(.tryPanel)
                    } else {
                        showsPermissions = true
                    }
                }
                .buttonStyle(GuidePrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier(showsPermissions ? "settings.tryPanel" : "guide.continue")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(canvas)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Color.primary.opacity(contrast == .increased ? 0.38 : 0.10))
                .frame(height: 1)
                .allowsHitTesting(false)
        }
    }
}

struct GuidePrimaryButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        let ink = Color(white: colorScheme == .dark ? 0.10 : 0.97)
        let fill = Color(white: colorScheme == .dark ? 0.97 : 0.12)
        HStack(spacing: 8) {
            configuration.label
                .font(.system(size: 13, weight: .semibold))
            Image(systemName: "return")
                .font(.system(size: 10, weight: .semibold))
                .frame(width: 21, height: 19)
                .background(ink.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
                .accessibilityHidden(true)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 10)
        .frame(minHeight: 34)
        .background(fill.opacity(configuration.isPressed ? 0.84 : 1), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .fixedSize(horizontal: true, vertical: false)
    }
}
