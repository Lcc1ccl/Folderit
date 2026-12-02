import AppKit
import FolderitDomain
import SwiftUI

struct FolderitMark: View {
    var body: some View {
        if let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
            let image = Bundle.main.image(forResource: name)
        {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            Image(systemName: "folder.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(.secondary)
                .padding(10)
        }
    }
}

struct SetupMasthead: View {
    enum Mode {
        case setup, navigation, search

        func title(in language: FolderitLanguage) -> String {
            switch self {
            case .setup: language.text("guide.setupTitle")
            case .navigation: language.text("guide.navigationTitle")
            case .search: language.text("guide.searchTitle")
            }
        }

        func detail(in language: FolderitLanguage) -> String {
            switch self {
            case .setup: language.text("guide.setupDetail")
            case .navigation: language.text("guide.navigationDetail")
            case .search: language.text("guide.searchDetail")
            }
        }
    }

    let mode: Mode
    let playback: GuidePlayback
    var glassTransparency: Double = 0.65
    let language: FolderitLanguage
    @State private var compact = false

    var body: some View {
        let layout =
            compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 22))
        layout {
            introduction.frame(maxWidth: .infinity, alignment: .leading)
            SetupFlowDemo(playback: playback, glassTransparency: glassTransparency, language: language)
                .frame(minWidth: compact ? 0 : 376, maxWidth: compact ? .infinity : 376)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) {
            $0.size.width < 630
        } action: {
            compact = $0
        }
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(mode.title(in: language))
                .font(.system(size: 27, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(mode.detail(in: language))
                .font(.system(size: 13))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)
        }
        .contentTransition(.opacity)
    }
}
