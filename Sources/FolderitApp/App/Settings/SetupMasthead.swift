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
            case .setup: language.text("settings.permissions")
            case .navigation: language.text("guide.navigationTitle")
            case .search: language.text("guide.searchTitle")
            }
        }

        func detail(in language: FolderitLanguage) -> String? {
            switch self {
            case .setup: nil
            case .navigation: language.text("guide.navigationDetail")
            case .search: language.text("guide.searchDetail")
            }
        }
    }

    let title: String
    var detail: String?

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: 34, weight: .semibold))
                .tracking(-0.9)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 460)
        .contentTransition(.opacity)
    }
}
