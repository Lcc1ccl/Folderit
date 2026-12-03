import FolderitDomain
import FolderitServices
import SwiftUI

struct AppearanceSettingsSection: View {
    @Bindable var state: SettingsWindowState
    let act: (SettingsAction) -> Void
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var language: FolderitLanguage { state.language }

    var body: some View {
        NativeSettingsForm {
            appearanceSection
            overlaySection
        }
    }

    private var appearanceSection: some View {
        Section {
            SettingsPictureRow(
                title: language.text("settings.appearance"),
                selection: Binding(
                    get: { state.appearance },
                    set: { act(.setAppearance($0)) }
                ),
                options: FolderitAppearance.allCases,
                previewSize: CGSize(width: 64, height: 42),
                caption: { appearanceTitle($0) },
                preview: { AppearancePreviewCard(appearance: $0) }
            )
            .accessibilityIdentifier("settings.appearance")

            LabeledContent(language.text("settings.glassTransparency")) {
                HStack(spacing: 10) {
                    GlassTransparencySwatch(
                        transparency: state.glassTransparency,
                        reduceTransparency: reduceTransparency
                    )
                    Slider(
                        value: Binding(
                            get: { state.glassTransparency },
                            set: { act(.setGlassTransparency($0)) }
                        ),
                        in: 0...1
                    )
                    .frame(width: 148)
                    .disabled(reduceTransparency)
                    .accessibilityLabel(language.text("settings.glassTransparency"))
                    .accessibilityValue(transparencyValueLabel)
                    .accessibilityIdentifier("settings.glassTransparency")

                    Text(transparencyValueLabel)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 42, alignment: .trailing)
                }
            }
        } footer: {
            if reduceTransparency {
                Text(language.text("settings.reduceTransparency"))
            }
        }
    }

    private var overlaySection: some View {
        Section(language.text("settings.group.overlay")) {
            SettingsPictureRow(
                title: language.text("settings.overlayPosition"),
                selection: Binding(
                    get: { state.searchOverlayPosition },
                    set: { act(.setSearchOverlayPosition($0)) }
                ),
                options: SearchOverlayPosition.allCases,
                previewSize: CGSize(width: 78, height: 46),
                caption: { position in
                    position == .vertical
                        ? language.text("settings.vertical")
                        : language.text("settings.horizontal")
                },
                preview: { OverlayPositionPreviewCard(position: $0) }
            )
            .accessibilityIdentifier("settings.searchOverlayPosition")

            SettingsPictureRow(
                title: language.text("settings.horizontalPlacement"),
                selection: Binding(
                    get: { state.horizontalPlacement },
                    set: { act(.setHorizontalPlacement($0)) }
                ),
                options: OverlayHorizontalPlacement.allCases,
                previewSize: CGSize(width: 78, height: 46),
                caption: { placement in
                    placement == .leading
                        ? language.text("settings.leading")
                        : language.text("settings.centered")
                },
                preview: { HorizontalPlacementPreviewCard(placement: $0) }
            )
            .accessibilityIdentifier("settings.horizontalPlacement")
        }
    }

    private func appearanceTitle(_ option: FolderitAppearance) -> String {
        switch option {
        case .system: language.text("settings.appearanceSystem")
        case .light: language.text("settings.appearanceLight")
        case .dark: language.text("settings.appearanceDark")
        }
    }

    private var transparencyValueLabel: String {
        if reduceTransparency || state.glassTransparency <= 0.02 {
            return language.text("settings.opaque")
        }
        return "\(Int((state.glassTransparency * 100).rounded()))%"
    }
}
