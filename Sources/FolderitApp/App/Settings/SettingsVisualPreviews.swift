import FolderitServices
import SwiftUI

struct AppearancePreviewCard: View {
    let appearance: FolderitAppearance

    var body: some View {
        switch appearance {
        case .light:
            windowSwatch(isDark: false)
        case .dark:
            windowSwatch(isDark: true)
        case .system:
            GeometryReader { proxy in
                ZStack {
                    windowSwatch(isDark: false)
                    windowSwatch(isDark: true)
                        .mask(
                            HStack(spacing: 0) {
                                Color.clear.frame(width: proxy.size.width * 0.5)
                                Color.black
                            }
                        )
                    Rectangle()
                        .fill(Color.primary.opacity(0.18))
                        .frame(width: 0.75)
                }
            }
        }
    }

    private func windowSwatch(isDark: Bool) -> some View {
        let wallTop = isDark
            ? Color(red: 0.11, green: 0.16, blue: 0.22)
            : Color(red: 0.87, green: 0.94, blue: 1.0)
        let wallBottom = isDark
            ? Color(red: 0.07, green: 0.10, blue: 0.15)
            : Color(red: 0.77, green: 0.89, blue: 0.99)
        let chrome = isDark ? Color(white: 0.22) : Color(white: 0.97)
        let content = isDark ? Color(white: 0.14) : Color.white
        let line = isDark ? Color.white.opacity(0.24) : Color.black.opacity(0.16)

        return ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: [wallTop, wallBottom], startPoint: .topLeading, endPoint: .bottomTrailing)

            VStack(spacing: 0) {
                HStack(spacing: 2.5) {
                    Circle().fill(Color.red.opacity(0.85)).frame(width: 3.5, height: 3.5)
                    Circle().fill(Color.orange.opacity(0.85)).frame(width: 3.5, height: 3.5)
                    Circle().fill(Color.green.opacity(0.85)).frame(width: 3.5, height: 3.5)
                    Spacer()
                }
                .padding(.horizontal, 4.5)
                .frame(height: 9)
                .background(chrome)

                VStack(alignment: .leading, spacing: 3.5) {
                    Capsule()
                        .fill(Color(nsColor: FolderitPalette.accent))
                        .frame(width: 24, height: 4)
                    Capsule()
                        .fill(line)
                        .frame(width: 34, height: 3)
                    Capsule()
                        .fill(line.opacity(0.7))
                        .frame(width: 20, height: 3)
                }
                .padding(5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(content)
            }
            .frame(width: 50, height: 32)
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.primary.opacity(isDark ? 0.22 : 0.14), lineWidth: 0.6)
            )
            .shadow(color: .black.opacity(0.14), radius: 2, x: 0, y: 1)
            .padding(5)
        }
    }
}

struct OverlayPositionPreviewCard: View {
    let position: SearchOverlayPosition

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(nsColor: .controlBackgroundColor),
                    Color.primary.opacity(0.05),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            switch position {
            case .vertical:
                VStack(spacing: 3) {
                    searchBarPill(width: 48, height: 8)
                    dialogBox(width: 54, height: 23)
                }
            case .horizontal:
                HStack(alignment: .top, spacing: 3) {
                    dialogBox(width: 36, height: 28)
                    sideOverlayPanel(width: 24, height: 26)
                }
            }
        }
    }

    private func searchBarPill(width: CGFloat, height: CGFloat) -> some View {
        HStack(spacing: 2.5) {
            Circle()
                .fill(Color.white.opacity(0.9))
                .frame(width: 3, height: 3)
            Capsule()
                .fill(Color.white.opacity(0.72))
                .frame(width: width * 0.45, height: 2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3.5)
        .frame(width: width, height: height)
        .background(Color(nsColor: FolderitPalette.accent).opacity(0.9), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
        )
    }

    private func sideOverlayPanel(width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 2) {
                Circle().fill(Color.white.opacity(0.9)).frame(width: 2.5, height: 2.5)
                Capsule().fill(Color.white.opacity(0.75)).frame(width: 11, height: 2)
            }
            Capsule().fill(Color.white.opacity(0.45)).frame(width: 14, height: 2)
            Capsule().fill(Color.white.opacity(0.32)).frame(width: 10, height: 2)
            Spacer(minLength: 0)
        }
        .padding(3.5)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(Color(nsColor: FolderitPalette.accent).opacity(0.9), in: RoundedRectangle(cornerRadius: 3.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
        )
    }

    private func dialogBox(width: CGFloat, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 2) {
                Circle().fill(Color.primary.opacity(0.22)).frame(width: 2.5, height: 2.5)
                Circle().fill(Color.primary.opacity(0.22)).frame(width: 2.5, height: 2.5)
                Spacer()
            }
            Capsule().fill(Color.primary.opacity(0.18)).frame(width: width * 0.52, height: 2.5)
            Capsule().fill(Color.primary.opacity(0.12)).frame(width: width * 0.36, height: 2.5)
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(width: width, height: height, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.7)
        )
    }
}

struct HorizontalPlacementPreviewCard: View {
    let placement: OverlayHorizontalPlacement

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(nsColor: .controlBackgroundColor),
                    Color.primary.opacity(0.05),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: placement == .leading ? .leading : .center, spacing: 3) {
                HStack(spacing: 2.5) {
                    Circle().fill(Color.white.opacity(0.9)).frame(width: 3, height: 3)
                    Capsule().fill(Color.white.opacity(0.72)).frame(width: 14, height: 2)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 3.5)
                .frame(width: 32, height: 8)
                .background(Color(nsColor: FolderitPalette.accent).opacity(0.9), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.5)
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 2) {
                        Circle().fill(Color.primary.opacity(0.22)).frame(width: 2.5, height: 2.5)
                        Circle().fill(Color.primary.opacity(0.22)).frame(width: 2.5, height: 2.5)
                        Spacer()
                    }
                    Capsule().fill(Color.primary.opacity(0.16)).frame(width: 28, height: 2.5)
                }
                .padding(4)
                .frame(width: 56, height: 22, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.7)
                )
            }
            .frame(width: 56)
        }
    }
}

struct GlassTransparencySwatch: View {
    let transparency: Double
    let reduceTransparency: Bool

    var body: some View {
        let clamped = reduceTransparency ? 0 : min(max(transparency, 0), 1)
        let surfaceOpacity = 1.0 - clamped * 0.75

        ZStack {
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color(nsColor: FolderitPalette.accent).opacity(0.88))
                    .frame(width: 8, height: 12)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.primary.opacity(0.28))
                    .frame(width: 8, height: 12)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.secondary.opacity(0.42))
                    .frame(width: 8, height: 12)
            }

            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(surfaceOpacity))
                .overlay {
                    HStack(spacing: 2.5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Capsule()
                            .fill(Color.primary.opacity(0.25))
                            .frame(width: 14, height: 2.5)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.18), lineWidth: 0.8)
                )
        }
        .frame(width: 38, height: 20)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .accessibilityHidden(true)
    }
}
