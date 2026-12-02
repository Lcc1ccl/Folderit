import AppKit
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

        var title: String {
            switch self {
            case .setup: "沿用 Finder 的位置"
            case .navigation: "试试自动定位"
            case .search: "试试文件搜索"
            }
        }

        var detail: String {
            switch self {
            case .setup: "在 Finder 中打开一个目录。下次打开或保存文件时，Folderit 会帮你定位到那里。"
            case .navigation: "先在 Finder 中打开一个目录，再打开下方的试用面板。面板会自动定位到这个目录。"
            case .search: "打开下方的试用面板，在附着的搜索框中输入文件或目录名。按回车即可定位。"
            }
        }
    }

    let mode: Mode
    let playback: GuidePlayback
    @State private var compact = false

    var body: some View {
        let layout =
            compact
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(spacing: 22))
        layout {
            introduction.frame(maxWidth: .infinity, alignment: .leading)
            SetupFlowDemo(playback: playback)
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
            Text(mode.title)
                .font(.system(size: 27, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Text(mode.detail)
                .font(.system(size: 13))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)
        }
        .contentTransition(.opacity)
    }
}
