import SwiftUI

private struct NavigationDemoCard<Content: View>: View {
    let isActive: Bool
    @ViewBuilder let content: Content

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

            content
        }
        .frame(width: 108, height: 58)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .opacity(isActive ? 1 : 0.48)
        .accessibilityHidden(true)
    }
}

private struct PhaseLoopModifier: ViewModifier {
    let isActive: Bool
    let staticPhase: Int
    let timeline: [(phase: Int, duration: Duration)]
    @Binding var phase: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool { isActive && !reduceMotion }

    func body(content: Content) -> some View {
        content.task(id: shouldAnimate) {
            guard shouldAnimate else {
                phase = staticPhase
                return
            }
            var index = 0
            while !Task.isCancelled {
                let step = timeline[index]
                withAnimation(.easeInOut(duration: 0.28)) {
                    phase = step.phase
                }
                do {
                    try await Task.sleep(for: step.duration)
                } catch {
                    return
                }
                index = (index + 1) % timeline.count
            }
        }
    }
}

private extension View {
    func phaseLoop(
        isActive: Bool,
        staticPhase: Int,
        timeline: [(phase: Int, duration: Duration)],
        phase: Binding<Int>
    ) -> some View {
        modifier(
            PhaseLoopModifier(
                isActive: isActive,
                staticPhase: staticPhase,
                timeline: timeline,
                phase: phase
            )
        )
    }
}

/// Finder active folder -> Open/Save dialog automatically switches to the same folder.
struct AutoNavigateDemoPreview: View {
    let isActive: Bool
    @State private var phase = 2

    private var isTransferring: Bool { phase == 1 || phase == 2 }
    private var isMatched: Bool { phase == 2 }

    var body: some View {
        NavigationDemoCard(isActive: isActive) {
            HStack(spacing: 5) {
                miniWindow(
                    isFinder: true,
                    activeRow: 1,
                    matched: true
                )

                Image(systemName: "arrow.right")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(isTransferring ? Color.accentColor : Color.secondary.opacity(0.45))
                    .offset(x: phase == 1 ? 1.5 : 0)
                    .scaleEffect(phase == 1 ? 1.12 : 1.0)

                miniWindow(
                    isFinder: false,
                    activeRow: isMatched ? 1 : 0,
                    matched: isMatched
                )
            }
        }
        .phaseLoop(
            isActive: isActive,
            staticPhase: 2,
            timeline: [
                (0, .milliseconds(800)),
                (1, .milliseconds(450)),
                (2, .milliseconds(1400)),
                (3, .milliseconds(450)),
            ],
            phase: $phase
        )
    }

    private func miniWindow(isFinder: Bool, activeRow: Int, matched: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 2) {
                Circle().fill(Color.primary.opacity(0.24)).frame(width: 2.5, height: 2.5)
                Circle().fill(Color.primary.opacity(0.24)).frame(width: 2.5, height: 2.5)
                Spacer()
                if !isFinder && matched {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 6.5))
                        .foregroundStyle(.green)
                        .transition(.scale.combined(with: .opacity))
                }
            }

            rowBar(highlighted: activeRow == 0 && matched)
            rowBar(highlighted: activeRow == 1 && matched)
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(width: 38, height: 36, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(
                    (!isFinder && matched) ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.16),
                    lineWidth: 0.8
                )
        )
    }

    private func rowBar(highlighted: Bool) -> some View {
        HStack(spacing: 2.5) {
            Image(systemName: "folder.fill")
                .font(.system(size: 5.5))
                .foregroundStyle(highlighted ? Color.white : Color.secondary.opacity(0.6))
            Capsule()
                .fill(highlighted ? Color.white.opacity(0.85) : Color.primary.opacity(0.18))
                .frame(height: 2.5)
        }
        .padding(.horizontal, 3)
        .frame(height: 8.5)
        .background(
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(highlighted ? Color.accentColor : Color.primary.opacity(0.05))
        )
    }
}

/// Attached search bar briefly displays the target folder echo, then returns to search input.
struct AutoNavigationEchoDemoPreview: View {
    let isActive: Bool
    @State private var phase = 2

    private var showsEcho: Bool { phase == 1 || phase == 2 }

    var body: some View {
        NavigationDemoCard(isActive: isActive) {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(
                            showsEcho
                                ? Color.accentColor.opacity(0.16)
                                : Color(nsColor: .windowBackgroundColor)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(
                                    showsEcho ? Color.accentColor.opacity(0.75) : Color.primary.opacity(0.16),
                                    lineWidth: 0.8
                                )
                        )

                    if showsEcho {
                        HStack(spacing: 4) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 7.5))
                                .foregroundStyle(Color.accentColor)
                            Capsule()
                                .fill(Color.accentColor.opacity(0.85))
                                .frame(width: 28, height: 3)
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark")
                                .font(.system(size: 6.5, weight: .bold))
                                .foregroundStyle(Color.accentColor)
                        }
                        .padding(.horizontal, 6)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 7))
                                .foregroundStyle(.secondary)
                            Capsule()
                                .fill(Color.primary.opacity(0.16))
                                .frame(width: 30, height: 2.5)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 6)
                        .transition(.opacity)
                    }
                }
                .frame(width: 76, height: 15)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 2) {
                        Circle().fill(Color.primary.opacity(0.22)).frame(width: 2.5, height: 2.5)
                        Circle().fill(Color.primary.opacity(0.22)).frame(width: 2.5, height: 2.5)
                        Spacer()
                    }
                    Capsule().fill(Color.primary.opacity(0.16)).frame(width: 40, height: 2.5)
                    Capsule().fill(Color.primary.opacity(0.10)).frame(width: 26, height: 2.5)
                }
                .padding(4.5)
                .frame(width: 82, height: 24, alignment: .topLeading)
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.7)
                )
            }
        }
        .phaseLoop(
            isActive: isActive,
            staticPhase: 2,
            timeline: [
                (0, .milliseconds(850)),
                (1, .milliseconds(350)),
                (2, .milliseconds(1400)),
                (3, .milliseconds(650)),
            ],
            phase: $phase
        )
    }
}

/// Double-tapping Option expands and collapses the search overlay drawer.
struct DoubleOptionDemoPreview: View {
    let isActive: Bool
    @State private var phase = 4

    private var isPressed: Bool { phase == 1 || phase == 3 }
    private var isExpanded: Bool { phase == 4 }

    var body: some View {
        NavigationDemoCard(isActive: isActive) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    if isPressed {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.45), lineWidth: 1.5)
                            .frame(width: 28, height: 24)
                    }

                    Text("⌥")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(isPressed ? Color.white : Color.primary)
                        .frame(width: 22, height: 19)
                        .background(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .fill(isPressed ? Color.accentColor : Color(nsColor: .windowBackgroundColor))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                                .strokeBorder(
                                    isPressed ? Color.accentColor : Color.primary.opacity(0.22),
                                    lineWidth: 0.8
                                )
                        )
                        .shadow(color: .black.opacity(isPressed ? 0 : 0.14), radius: 0.5, x: 0, y: 1.2)
                        .offset(y: isPressed ? 1.2 : 0)
                }
                .frame(width: 28, height: 24)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 3) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 6.5, weight: .medium))
                            .foregroundStyle(isExpanded ? Color.accentColor : .secondary)
                        Capsule()
                            .fill(isExpanded ? Color.primary.opacity(0.32) : Color.primary.opacity(0.16))
                            .frame(width: 28, height: 2.5)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 4.5)
                    .frame(height: 11)

                    if isExpanded {
                        Divider().opacity(0.5)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color.accentColor.opacity(0.85))
                            .frame(height: 6.5)
                            .padding(.horizontal, 4)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Color.primary.opacity(0.12))
                            .frame(height: 6.5)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.vertical, 2)
                .frame(width: 56, height: isExpanded ? 36 : 14, alignment: .top)
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(
                            isExpanded ? Color.accentColor.opacity(0.65) : Color.primary.opacity(0.16),
                            lineWidth: 0.8
                        )
                )
            }
        }
        .phaseLoop(
            isActive: isActive,
            staticPhase: 4,
            timeline: [
                (0, .milliseconds(800)),
                (1, .milliseconds(220)),
                (2, .milliseconds(160)),
                (3, .milliseconds(220)),
                (4, .milliseconds(1500)),
            ],
            phase: $phase
        )
    }
}

/// Typing in Finder opens the floating search pill and selects the matching row.
struct FinderTypeSearchDemoPreview: View {
    let isActive: Bool
    @State private var phase = 2

    private var showsSearchBar: Bool { phase == 1 || phase == 2 }
    private var hasSelection: Bool { phase == 2 }

    var body: some View {
        NavigationDemoCard(isActive: isActive) {
            ZStack(alignment: .bottomTrailing) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 1.8) {
                            Circle().fill(Color.primary.opacity(0.24)).frame(width: 2.3, height: 2.3)
                            Circle().fill(Color.primary.opacity(0.24)).frame(width: 2.3, height: 2.3)
                            Circle().fill(Color.primary.opacity(0.24)).frame(width: 2.3, height: 2.3)
                        }
                        Capsule().fill(Color.primary.opacity(0.14)).frame(width: 11, height: 2)
                        Capsule().fill(Color.primary.opacity(0.10)).frame(width: 9, height: 2)
                        Spacer(minLength: 0)
                    }
                    .padding(4)
                    .frame(width: 20, alignment: .topLeading)
                    .background(Color.primary.opacity(0.04))

                    Divider().opacity(0.5)

                    VStack(alignment: .leading, spacing: 3) {
                        finderRow(selected: false, width: 32)
                        finderRow(selected: hasSelection, width: 42)
                        finderRow(selected: false, width: 28)
                        Spacer(minLength: 0)
                    }
                    .padding(4.5)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .frame(width: 88, height: 42)
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.8)
                )

                if showsSearchBar {
                    HStack(spacing: 2.5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 6, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                        Capsule()
                            .fill(Color.primary.opacity(0.55))
                            .frame(width: hasSelection ? 20 : 10, height: 2.2)
                        Rectangle()
                            .fill(Color.accentColor)
                            .frame(width: 1, height: 6)
                    }
                    .padding(.horizontal, 4.5)
                    .frame(height: 12)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule()
                            .strokeBorder(Color.accentColor.opacity(0.65), lineWidth: 0.7)
                    )
                    .shadow(color: .black.opacity(0.14), radius: 2, x: 0, y: 1)
                    .padding(4)
                    .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .bottomTrailing)))
                }
            }
        }
        .phaseLoop(
            isActive: isActive,
            staticPhase: 2,
            timeline: [
                (0, .milliseconds(800)),
                (1, .milliseconds(550)),
                (2, .milliseconds(1450)),
                (3, .milliseconds(450)),
            ],
            phase: $phase
        )
    }

    private func finderRow(selected: Bool, width: CGFloat) -> some View {
        HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 1, style: .continuous)
                .fill(selected ? Color.white.opacity(0.9) : Color.secondary.opacity(0.45))
                .frame(width: 4.5, height: 5.5)
            Capsule()
                .fill(selected ? Color.white.opacity(0.9) : Color.primary.opacity(0.18))
                .frame(width: width, height: 2.5)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 3.5)
        .frame(height: 8.5)
        .background(
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(selected ? Color.accentColor : Color.clear)
        )
    }
}
