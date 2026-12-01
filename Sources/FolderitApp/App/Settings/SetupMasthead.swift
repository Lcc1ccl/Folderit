import AppKit
import SwiftUI

struct FolderitMark: View {
    var body: some View {
        if Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") != nil {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            Image(systemName: "folder.fill")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundStyle(.white)
                .padding(10)
                .background(
                    Color(red: 0.06, green: 0.25, blue: 0.26),
                    in: RoundedRectangle(cornerRadius: 12))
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
                .frame(width: compact ? 286 : 344, height: compact ? 161 : 194)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: Bool.self) {
            $0.size.width < 630
        } action: {
            compact = $0
        }
        .foregroundStyle(.white)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.055, green: 0.23, blue: 0.25),
                    Color(red: 0.08, green: 0.33, blue: 0.32),
                ],
                startPoint: .bottomLeading, endPoint: .topTrailing),
            in: RoundedRectangle(cornerRadius: 15)
        )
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
                .foregroundStyle(Color(red: 0.86, green: 0.94, blue: 0.92))
        }
        .contentTransition(.opacity)
    }
}
