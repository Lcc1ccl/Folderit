import AVFoundation
import AppKit
import FolderitServices
import FolderitDomain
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

    func caption(in language: FolderitLanguage) -> String {
        switch self {
        case .finder: language.text("guide.finderStage")
        case .panel: language.text("guide.panelStage")
        case .search: language.text("guide.searchStage")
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

    func jump(to target: GuideStage) {
        stage = target
        resumeTime = target.posterTime
        ended = false
        if let player {
            player.seek(to: target.posterTime, toleranceBefore: .zero, toleranceAfter: .zero)
        }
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var windowActivity
    @ObservedObject var playback: GuidePlayback
    var glassTransparency: Double = 0.65
    let language: FolderitLanguage
    private var storyboard: Bool { reduceMotion || !playback.hasMovie }
    private var showsCompletion: Bool { playback.ended && !storyboard }
    private var poster: NSImage? {
        let name = showsCompletion ? "completed" : "stage-\(playback.stage.rawValue)"
        return Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Guide")
            .flatMap(NSImage.init(contentsOf:))
    }
    private var controlLabel: String {
        if storyboard { return language.text(playback.stage == .search ? "guide.firstStep" : "guide.next") }
        if playback.ended { return language.text("guide.replay") }
        return language.text(playback.wantsPlayback ? "guide.pause" : "guide.resume")
    }

    var body: some View {
        Color(nsColor: .windowBackgroundColor)
            .aspectRatio(16 / 9, contentMode: .fit)
            .overlay {
                Group {
                    if let image = poster {
                        Image(nsImage: image).resizable().scaledToFit()
                    }
                    if !storyboard, let player = playback.player {
                        GuideVideoSurface(player: player)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .overlay(alignment: .bottom) {
                floatingControlCapsule
                    .padding(10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                if contrast == .increased {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(language.text("guide.accessibilityLabel"))
            .onAppear { updateActivity() }
            .onDisappear { playback.update(visibleAndActive: false, allowsMotion: false) }
            .onChange(of: windowActivity) { _, _ in updateActivity() }
            .onChange(of: reduceMotion) { _, _ in updateActivity() }
    }

    @ViewBuilder
    private var floatingControlCapsule: some View {
        let barContent = HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(GuideStage.allCases, id: \.rawValue) { stage in
                    let active = playback.stage == stage
                    Button {
                        playback.jump(to: stage)
                    } label: {
                        Capsule()
                            .fill(active ? Color(nsColor: FolderitPalette.accent) : Color.secondary.opacity(0.45))
                            .frame(width: active ? 16 : 6, height: 6)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 1)
                            .contentShape(Rectangle())
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: playback.stage)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.text("guide.stepAccessibility", stage.rawValue, stage.caption(in: language)))
                }
            }
            Text(showsCompletion ? language.text("guide.completed") : playback.stage.caption(in: language))
                .font(.system(size: 11.5, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 4)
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
                .frame(width: 26, height: 22)
            }
            .buttonStyle(.plain)
            .help(controlLabel)
            .accessibilityLabel(controlLabel)
            .accessibilityIdentifier("Folderit.Guide.Playback")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)

        if #available(macOS 26.0, *), !reduceTransparency, glassTransparency > 0.02 {
            let style: Glass = glassTransparency >= 0.78 ? .clear : .regular
            let veilOpacity = glassTransparency < 0.65 ? ((0.65 - glassTransparency) / 0.65) * 0.78 : 0
            GlassEffectContainer(spacing: 8) {
                barContent
                    .background {
                        if veilOpacity > 0 {
                            Capsule().fill(Color(nsColor: .windowBackgroundColor).opacity(veilOpacity))
                        }
                    }
                    .glassEffect(style, in: Capsule())
            }
        } else {
            barContent
                .background(Color(nsColor: .windowBackgroundColor), in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.75)
                }
        }
    }

    private func updateActivity() {
        playback.update(visibleAndActive: windowActivity != .inactive, allowsMotion: !reduceMotion)
    }
}
