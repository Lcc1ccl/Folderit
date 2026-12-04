import AVFoundation
import AppKit
import FolderitServices
import FolderitDomain
import SwiftUI

/// Frame times match the two compositions in tools/onboarding-film/timeline.json.
enum GuideClip: String, CaseIterable {
    case dialog, finder

    var movieName: String { self == .dialog ? "FinderToPanel" : "FinderSearch" }
    var titleKey: String { self == .dialog ? "guide.dialogClip" : "guide.finderClip" }
    var completionKey: String { self == .dialog ? "guide.completed" : "guide.finderCompleted" }
    private var stageStarts: [Int64] { self == .dialog ? [0, 53, 132] : [0, 79, 145] }
    private var posterFrames: [Int64] { self == .dialog ? [0, 76, 154] : [42, 123, 190] }
    var resultTime: CMTime { CMTime(value: self == .dialog ? 233 : 163, timescale: 30) }

    func stage(at seconds: Double) -> GuideStage {
        if seconds < startTime(.second).seconds { return .first }
        if seconds < startTime(.third).seconds { return .second }
        return .third
    }

    func startTime(_ stage: GuideStage) -> CMTime {
        CMTime(value: stageStarts[stage.rawValue - 1], timescale: 30)
    }

    func posterTime(_ stage: GuideStage) -> CMTime {
        CMTime(value: posterFrames[stage.rawValue - 1], timescale: 30)
    }

    func posterName(_ stage: GuideStage, completed: Bool) -> String {
        let prefix = self == .dialog ? "" : "finder-"
        return prefix + (completed ? "completed" : "stage-\(stage.rawValue)")
    }

    func caption(_ stage: GuideStage, in language: FolderitLanguage) -> String {
        let key = switch (self, stage) {
        case (.dialog, .first): "guide.dialogPurpose"
        case (.dialog, .second): "guide.panelStage"
        case (.dialog, .third): "guide.searchStage"
        case (.finder, .first): "guide.finderStage"
        case (.finder, .second): "guide.finderTyping"
        case (.finder, .third): "guide.finderReturn"
        }
        return language.text(key)
    }
}

enum GuideStage: Int, CaseIterable {
    case first = 1
    case second, third

    var next: Self {
        switch self {
        case .first: .second
        case .second: .third
        case .third: .first
        }
    }
}

@MainActor
final class GuidePlayback: ObservableObject {
    @Published private(set) var clip = GuideClip.dialog
    @Published var stage = GuideStage.first
    @Published var wantsPlayback = true
    @Published var ended = false
    @Published var mediaFailed = false
    @Published private(set) var player: AVPlayer?
    @Published private var reachedResult = false
    private var resumeTime = CMTime.zero
    private var visibleAndActive = false
    private var allowsMotion = false
    private var timeObserver: Any?
    private var observers = [NSObjectProtocol]()
    private var statusObserver: NSKeyValueObservation?
    private let guideDirectory: URL?

    init(guideDirectory: URL? = Bundle.main.resourceURL?.appendingPathComponent("Guide", isDirectory: true)) {
        self.guideDirectory = guideDirectory
    }

    private var movieURL: URL? {
        guard let url = guideDirectory?.appendingPathComponent(clip.movieName + ".mp4"),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    var hasMovie: Bool { movieURL != nil && !mediaFailed }

    var showsResult: Bool {
        if ended { return true }
        if player != nil { return reachedResult }
        return clip.posterTime(stage) >= clip.resultTime
    }

    func select(_ target: GuideClip) {
        guard clip != target else { return }
        releasePlayer()
        clip = target
        resumeTime = .zero
        updatePosition(at: resumeTime)
        mediaFailed = false
        ended = false
        wantsPlayback = true
        update(visibleAndActive: visibleAndActive, allowsMotion: allowsMotion)
    }

    private func loadPlayer() {
        guard player == nil, let movieURL else { return }
        let item = AVPlayerItem(url: movieURL)
        let player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        self.player = player
        player.seek(to: resumeTime, toleranceBefore: .zero, toleranceAfter: .zero)
        let interval = CMTime(value: 1, timescale: 30)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) {
            [weak self, weak player] time in
            MainActor.assumeIsolated {
                guard let self, let player, self.player === player else { return }
                self.updatePosition(at: time)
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
                    self.stage = .third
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

    private func updatePosition(at time: CMTime) {
        guard time.isNumeric else { return }
        let current = clip.stage(at: time.seconds)
        if stage != current { stage = current }
        let showsResult = time >= clip.resultTime
        if reachedResult != showsResult { reachedResult = showsResult }
    }

    private func releasePlayer() {
        guard let player else { return }
        player.pause()
        let time = player.currentTime()
        if time.isNumeric, player.currentItem?.status == .readyToPlay {
            resumeTime = time
            updatePosition(at: time)
        }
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
        jump(to: stage.next)
        wantsPlayback = false
    }

    func jump(to target: GuideStage) {
        let time = player == nil ? clip.posterTime(target) : clip.startTime(target)
        resumeTime = time
        ended = false
        updatePosition(at: time)
        player?.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func toggle() {
        if ended {
            ended = false
            resumeTime = .zero
            updatePosition(at: resumeTime)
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
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.controlActiveState) private var windowActivity
    @ObservedObject var playback: GuidePlayback
    let language: FolderitLanguage
    private var storyboard: Bool { reduceMotion || !playback.hasMovie }
    private var poster: NSImage? {
        let name = playback.clip.posterName(playback.stage, completed: playback.ended)
        return Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Guide")
            .flatMap(NSImage.init(contentsOf:))
    }
    private var controlLabel: String {
        if storyboard { return language.text(playback.stage == .third ? "guide.firstStep" : "guide.next") }
        if playback.ended { return language.text("guide.replay") }
        return language.text(playback.wantsPlayback ? "guide.pause" : "guide.resume")
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker(language.text("guide.accessibilityLabel"), selection: Binding(get: { playback.clip }, set: { playback.select($0) })) {
                ForEach(GuideClip.allCases, id: \.self) { clip in
                    Text(language.text(clip.titleKey)).tag(clip)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .accessibilityIdentifier("Folderit.Guide.Clip")

            preview
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("guide.accessibilityLabel"))
        .accessibilityIdentifier("Folderit.Guide.Demo")
        .onAppear { updateActivity() }
        .onDisappear { playback.update(visibleAndActive: false, allowsMotion: false) }
        .onChange(of: windowActivity) { _, _ in updateActivity() }
        .onChange(of: reduceMotion) { _, _ in updateActivity() }
    }

    private var preview: some View {
        let frame = RoundedRectangle(cornerRadius: 14)
        return VStack(spacing: 0) {
            Color(white: 0.125)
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
            Divider()
            playbackControls
                .background(Color(nsColor: .controlBackgroundColor))
        }
        .clipShape(frame)
        .overlay {
            frame.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.38 : 0.12))
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.12), radius: 16, y: 7)
    }

    private var playbackControls: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(GuideStage.allCases, id: \.rawValue) { stage in
                    let active = playback.stage == stage
                    Button {
                        playback.jump(to: stage)
                    } label: {
                        Capsule()
                            .fill(active ? Color(nsColor: FolderitPalette.accent) : Color.secondary.opacity(0.55))
                            .frame(width: active ? 14 : 5, height: 5)
                            .frame(width: 20, height: 26)
                            .contentShape(Rectangle())
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: playback.stage)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.text("guide.stepAccessibility", stage.rawValue,
                                                      playback.clip.caption(stage, in: language)))
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
            Text(playback.showsResult ? language.text(playback.clip.completionKey) : playback.clip.caption(playback.stage, in: language))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(2, reservesSpace: true)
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
                .frame(width: 28, height: 26)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(controlLabel)
            .accessibilityLabel(controlLabel)
            .accessibilityIdentifier("Folderit.Guide.Playback")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
    }

    private func updateActivity() {
        playback.update(visibleAndActive: windowActivity != .inactive, allowsMotion: !reduceMotion)
    }
}
