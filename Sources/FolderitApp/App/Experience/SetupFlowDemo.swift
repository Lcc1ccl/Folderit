import AVFoundation
import AppKit
import SwiftUI

/// Frame times match the scenes in tools/onboarding-film/timeline.json.
enum GuideStage: Int, CaseIterable {
    case finder = 1
    case panel, search

    init(seconds: Double) {
        if seconds < 120.0 / 30.0 {
            self = .finder
        } else if seconds < 270.0 / 30.0 {
            self = .panel
        } else {
            self = .search
        }
    }

    var caption: String {
        switch self {
        case .finder: "在 Finder 中打开目录"
        case .panel: "打开面板，自动定位到刚才的目录"
        case .search: "点搜索框，输入文件名并按回车"
        }
    }

    var next: Self {
        switch self {
        case .finder: .panel
        case .panel: .search
        case .search: .finder
        }
    }

    // Match the stills exported by render.mjs when switching back to motion.
    var posterTime: CMTime {
        let frame: Int64 =
            switch self {
            case .finder: 90
            case .panel: 234
            case .search: 387
            }
        return CMTime(value: frame, timescale: 30)
    }
}

@MainActor
final class GuidePlayback: ObservableObject {
    @Published var stage = GuideStage.finder
    @Published var wantsPlayback = true
    @Published var ended = false
    @Published var mediaFailed = false
    @Published private(set) var player: AVPlayer?
    private var resumeTime = CMTime.zero
    private var visibleAndActive = false
    private var allowsMotion = false
    private var timeObserver: Any?
    private var observers = [NSObjectProtocol]()
    private var statusObserver: NSKeyValueObservation?
    private let movieURL: URL?

    init(movieURL: URL? = Bundle.main.url(forResource: "FinderToPanel", withExtension: "mp4", subdirectory: "Guide")) {
        self.movieURL = movieURL
    }

    var hasMovie: Bool { movieURL != nil && !mediaFailed }

    private func loadPlayer() {
        guard player == nil, let movieURL else { return }
        let item = AVPlayerItem(url: movieURL)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        self.player = player
        player.seek(to: resumeTime, toleranceBefore: .zero, toleranceAfter: .zero)
        let interval = CMTime(value: 1, timescale: 8)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) {
            [weak self, weak player] time in
            MainActor.assumeIsolated {
                guard let self, let player, self.player === player else { return }
                let current = GuideStage(seconds: time.seconds)
                if self.stage != current { self.stage = current }
            }
        }
        observers.append(
            NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.player?.currentItem === item else { return }
                    self.ended = true
                    self.wantsPlayback = false
                    self.stage = .search
                    self.releasePlayer()
                }
            })
        statusObserver = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            guard item.status == .failed else { return }
            Task { @MainActor [weak self] in
                guard let self, self.player?.currentItem === item else { return }
                self.mediaFailed = true
                self.releasePlayer()
            }
        }
    }

    private func releasePlayer() {
        guard let player else { return }
        player.pause()
        let time = player.currentTime()
        if time.isNumeric, player.currentItem?.status == .readyToPlay { resumeTime = time }
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
        statusObserver = nil
        player.replaceCurrentItem(with: nil)
        self.player = nil
    }

    func update(visibleAndActive: Bool, allowsMotion: Bool) {
        self.visibleAndActive = visibleAndActive
        self.allowsMotion = allowsMotion
        guard visibleAndActive, allowsMotion, hasMovie, !ended else {
            releasePlayer()
            return
        }
        loadPlayer()
        if wantsPlayback { player?.play() } else { player?.pause() }
    }

    func advanceStoryboard() {
        stage = stage.next
        resumeTime = stage.posterTime
        ended = false
        wantsPlayback = false
    }

    func toggle() {
        if ended {
            ended = false
            stage = .finder
            resumeTime = .zero
        }
        wantsPlayback.toggle()
        update(visibleAndActive: visibleAndActive, allowsMotion: allowsMotion)
    }
}

private struct GuideVideoSurface: NSViewRepresentable {
    let player: AVPlayer

    final class Surface: NSView {
        let videoLayer = AVPlayerLayer()
        override init(frame frameRect: NSRect) {
            super.init(frame: frameRect)
            wantsLayer = true
            videoLayer.videoGravity = .resizeAspect
            layer?.addSublayer(videoLayer)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) unavailable") }
        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            videoLayer.frame = bounds
            CATransaction.commit()
        }
    }
    func makeNSView(context: Context) -> Surface {
        let surface = Surface(frame: .zero)
        surface.videoLayer.player = player
        return surface
    }
    func updateNSView(_ view: Surface, context: Context) {
        if view.videoLayer.player !== player { view.videoLayer.player = player }
    }
    static func dismantleNSView(_ view: Surface, coordinator: ()) { view.videoLayer.player = nil }
}

struct SetupFlowDemo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var windowActivity
    @ObservedObject var playback: GuidePlayback
    private var storyboard: Bool { reduceMotion || !playback.hasMovie }
    private var showsCompletion: Bool { playback.ended && !storyboard }
    private var poster: NSImage? {
        let name = showsCompletion ? "completed" : "stage-\(playback.stage.rawValue)"
        return Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Guide")
            .flatMap(NSImage.init(contentsOf:))
    }
    private var controlLabel: String {
        if storyboard { return playback.stage == .search ? "返回第一步" : "下一步" }
        if playback.ended { return "重播演示" }
        return playback.wantsPlayback ? "暂停演示" : "继续演示"
    }

    var body: some View {
        VStack(spacing: 0) {
            Color(nsColor: .windowBackgroundColor)
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    if let image = poster {
                        Image(nsImage: image).resizable().scaledToFit()
                    }
                    if !storyboard, let player = playback.player {
                        GuideVideoSurface(player: player)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            HStack(spacing: 8) {
                Text(showsCompletion ? "已在打开面板中选中文件" : playback.stage.caption)
                    .font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 2)
                Button {
                    if storyboard { playback.advanceStoryboard() } else { playback.toggle() }
                } label: {
                    Image(
                        systemName: storyboard
                            ? "arrow.right"
                            : playback.ended
                                ? "arrow.counterclockwise" : playback.wantsPlayback ? "pause.fill" : "play.fill"
                    )
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 27, height: 23)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(controlLabel)
                .accessibilityLabel(controlLabel)
                .accessibilityIdentifier("Folderit.Guide.Playback")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(minHeight: 31)
            .background(Color(nsColor: .controlBackgroundColor))
            .overlay(alignment: .top) { Divider() }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay {
            if contrast == .increased {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Folderit 操作演示")
        .onAppear { updateActivity() }
        .onDisappear { playback.update(visibleAndActive: false, allowsMotion: false) }
        .onChange(of: windowActivity) { _, _ in updateActivity() }
        .onChange(of: reduceMotion) { _, _ in updateActivity() }
    }

    private func updateActivity() {
        playback.update(visibleAndActive: windowActivity != .inactive, allowsMotion: !reduceMotion)
    }
}
