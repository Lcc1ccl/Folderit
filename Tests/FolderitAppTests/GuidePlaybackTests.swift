import AVFoundation
import Foundation
import Testing

@testable import FolderitApp

@MainActor
struct GuidePlaybackTests {
    private var project: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private var movieURL: URL { project.appendingPathComponent("scripts/resources/Guide/FinderToPanel.mp4") }

    @Test func storyboardFollowsTheExportedFilmWithoutLoadingAPlayer() async throws {
        struct Timeline: Decodable {
            let fps: Int32
            let frames: Int64
            let stageStarts: [Int64]
            let stillFrames: [Int64]
        }
        let manifest = project.appendingPathComponent("tools/onboarding-film/timeline.json")
        let timeline = try JSONDecoder().decode(Timeline.self, from: Data(contentsOf: manifest))
        try #require(timeline.stageStarts.count == GuideStage.allCases.count)
        try #require(timeline.stillFrames.count == GuideStage.allCases.count)

        let guide = GuidePlayback(movieURL: movieURL)
        let duration = try await AVURLAsset(url: movieURL).load(.duration)
        #expect(duration == CMTime(value: timeline.frames, timescale: timeline.fps))
        guide.update(visibleAndActive: true, allowsMotion: false)
        for (index, stage) in GuideStage.allCases.enumerated() {
            let first = CMTime(value: timeline.stageStarts[index], timescale: timeline.fps)
            let still = CMTime(value: timeline.stillFrames[index], timescale: timeline.fps)
            #expect(guide.stage == stage)
            #expect(GuideStage(seconds: first.seconds) == stage)
            if index > 0 {
                #expect(GuideStage(seconds: first.seconds - 1 / Double(timeline.fps)) == GuideStage.allCases[index - 1])
            }
            #expect(stage.posterTime == still)
            #expect(GuideStage(seconds: still.seconds) == stage)
            #expect(guide.player == nil)
            guide.advanceStoryboard()
        }
        #expect(guide.stage == .finder)
        #expect(!guide.wantsPlayback)
        #expect(guide.player == nil)
    }

    @Test func returningFromAStoryboardSeeksToItsDisplayedFrame() async throws {
        let guide = GuidePlayback(movieURL: movieURL)
        #expect(guide.player == nil)
        guide.update(visibleAndActive: true, allowsMotion: false)
        guide.advanceStoryboard()
        guide.advanceStoryboard()
        #expect(guide.stage == .search)
        #expect(guide.player == nil)

        guide.update(visibleAndActive: true, allowsMotion: true)
        let player = try #require(guide.player)
        try await waitUntil { abs(player.currentTime().seconds - GuideStage.search.posterTime.seconds) < 0.10 }
        #expect(guide.stage == .search)
        #expect(player.rate == 0)
        guide.update(visibleAndActive: false, allowsMotion: false)
        #expect(guide.player == nil)
        #expect(player.currentItem == nil)

        guide.update(visibleAndActive: true, allowsMotion: true)
        let reopened = try #require(guide.player)
        try await waitUntil { abs(reopened.currentTime().seconds - GuideStage.search.posterTime.seconds) < 0.10 }
        #expect(!guide.wantsPlayback)
        #expect(reopened.rate == 0)
        guide.update(visibleAndActive: false, allowsMotion: false)
    }

    @Test func finishedMovieWaitsForAnExplicitReplayAcrossWindowReentry() async throws {
        let guide = GuidePlayback(movieURL: movieURL)
        guide.update(visibleAndActive: true, allowsMotion: true)
        let player = try #require(guide.player)
        let item = try #require(player.currentItem)
        try await waitUntil { item.status == .readyToPlay }
        let duration = try await item.asset.load(.duration)
        await player.seek(
            to: duration - CMTime(value: 3, timescale: 30),
            toleranceBefore: .zero, toleranceAfter: .zero)
        try await waitUntil { guide.ended }
        #expect(guide.stage == .search)
        #expect(guide.player == nil)

        guide.update(visibleAndActive: false, allowsMotion: false)
        guide.update(visibleAndActive: true, allowsMotion: true)
        #expect(guide.player == nil)
        #expect(!guide.wantsPlayback)
        guide.toggle()
        #expect(guide.stage == .finder)
        #expect(guide.wantsPlayback)
        #expect(guide.player != nil)
        guide.update(visibleAndActive: false, allowsMotion: false)
    }

    @Test func jumpingToAStageUpdatesStoryboardAndResetsCompletion() async throws {
        let guide = GuidePlayback(movieURL: movieURL)
        guide.ended = true
        guide.jump(to: .search)
        #expect(guide.stage == .search)
        #expect(!guide.ended)

        guide.update(visibleAndActive: true, allowsMotion: true)
        let player = try #require(guide.player)
        try await waitUntil { abs(player.currentTime().seconds - GuideStage.search.posterTime.seconds) < 0.10 }

        guide.jump(to: .panel)
        try await waitUntil { abs(player.currentTime().seconds - GuideStage.panel.posterTime.seconds) < 0.10 }
        #expect(guide.stage == .panel)
        guide.update(visibleAndActive: false, allowsMotion: false)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(25)) }
        try #require(condition(), "The bundled onboarding movie did not reach the expected playback state.")
    }
}
