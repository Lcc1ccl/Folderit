import SwiftUI

enum SettingsMetrics {
    static let paneWidth: CGFloat = 540
    static let defaultSettingsSize = CGSize(width: paneWidth, height: 420)
    static let minSettingsHeight: CGFloat = 160
    static let maxSettingsHeight: CGFloat = 640
    static let selectionRingInset: CGFloat = 4
    static let pictureOptionSpacing: CGFloat = 8
}

private struct PreferredContentHeightKey: EnvironmentKey {
    static let defaultValue: (@MainActor (CGFloat) -> Void)? = nil
}

extension EnvironmentValues {
    var onPreferredContentHeight: (@MainActor (CGFloat) -> Void)? {
        get { self[PreferredContentHeightKey.self] }
        set { self[PreferredContentHeightKey.self] = newValue }
    }
}

struct NativeSettingsForm<Content: View>: View {
    @Environment(\.onPreferredContentHeight) private var onPreferredContentHeight
    @ViewBuilder let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView(.vertical) {
            Form {
                content
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: SettingsMetrics.paneWidth)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                onPreferredContentHeight?(height)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: SettingsMetrics.paneWidth)
    }
}

struct NativeStatusLabel: View {
    let title: String
    let color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.primary)
        }
        .fixedSize()
    }
}

enum SettingsPictureRowSelection {
    static func wrapped<T: Hashable>(
        in options: [T],
        from current: T,
        offset: Int
    ) -> T? {
        guard !options.isEmpty, let currentIndex = options.firstIndex(of: current) else { return nil }
        let count = options.count
        let newIndex = ((currentIndex + offset) % count + count) % count
        return options[newIndex]
    }
}

struct SettingsPictureRow<T: Hashable & Identifiable, Preview: View>: View {
    let title: String
    @Binding var selection: T
    let options: [T]
    var previewSize: CGSize = CGSize(width: 68, height: 44)
    let caption: (T) -> String
    @ViewBuilder let preview: (T) -> Preview

    @FocusState private var focusedOption: T?
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LabeledContent {
            HStack(alignment: .top, spacing: SettingsMetrics.pictureOptionSpacing) {
                ForEach(options) { option in
                    let isSelected = selection == option
                    Button {
                        selectOption(option)
                    } label: {
                        VStack(spacing: 4) {
                            preview(option)
                                .frame(width: previewSize.width, height: previewSize.height)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
                                )
                                .settingsSelectionRing(isSelected, cornerRadius: 6)

                            Text(caption(option))
                                .font(.system(size: 11, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(isSelected ? Color.primary : Color.secondary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: previewSize.width + SettingsMetrics.selectionRingInset * 2)
                        }
                    }
                    .buttonStyle(.plain)
                    .focusable()
                    .focused($focusedOption, equals: option)
                    .focusEffectDisabled()
                    .onKeyPress(.leftArrow) {
                        selectRelative(offset: backwardStep)
                        return .handled
                    }
                    .onKeyPress(.rightArrow) {
                        selectRelative(offset: forwardStep)
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        selectRelative(offset: -1)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        selectRelative(offset: 1)
                        return .handled
                    }
                    .onKeyPress(.space) {
                        selectOption(option)
                        return .handled
                    }
                    .onKeyPress(.return) {
                        selectOption(option)
                        return .handled
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(caption(option))
                    .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : [.isButton])
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(title)
        } label: {
            Text(title)
        }
    }

    private var backwardStep: Int { layoutDirection == .rightToLeft ? 1 : -1 }
    private var forwardStep: Int { -backwardStep }

    private func selectOption(_ target: T) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.15)) {
            selection = target
            focusedOption = target
        }
    }

    private func selectRelative(offset: Int) {
        let current = focusedOption ?? selection
        guard let next = SettingsPictureRowSelection.wrapped(
            in: options,
            from: current,
            offset: offset
        ) else { return }
        selectOption(next)
    }
}

extension View {
    func settingsSelectionRing(
        _ isOn: Bool,
        cornerRadius: CGFloat = 6
    ) -> some View {
        let gap = SettingsMetrics.selectionRingInset / 2
        let width = SettingsMetrics.selectionRingInset / 2
        return padding(SettingsMetrics.selectionRingInset)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius + gap + width, style: .continuous)
                    .strokeBorder(
                        isOn ? Color.accentColor : Color.clear,
                        lineWidth: width
                    )
            )
    }

    @ViewBuilder
    func primaryNativeButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }

    @ViewBuilder
    func secondaryNativeButton() -> some View {
        if #available(macOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered)
        }
    }
}
