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

    private var guideDirectory: URL { project.appendingPathComponent("scripts/resources/Guide", isDirectory: true) }

    @Test(arguments: GuideClip.allCases)
    func storyboardFollowsTheExportedFilmWithoutLoadingAPlayer(_ clip: GuideClip) async throws {
        struct Manifest: Decodable {
            struct Timeline: Decodable {
                let id: String
                let frames: Int64
                let stageStarts: [Int64]
                let resultFrame: Int64
                let stillFrames: [Int64]
            }
            let fps: Int32
            let dialog: Timeline
            let finder: Timeline
        }
        let manifestURL = project.appendingPathComponent("tools/onboarding-film/timeline.json")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: manifestURL))
        let timeline = clip == .dialog ? manifest.dialog : manifest.finder
        #expect(timeline.id == clip.movieName)
        try #require(timeline.stageStarts.count == GuideStage.allCases.count)
        try #require(timeline.stillFrames.count == GuideStage.allCases.count)

        let guide = GuidePlayback(guideDirectory: guideDirectory)
        guide.select(clip)
        let movie = guideDirectory.appendingPathComponent(clip.movieName + ".mp4")
        let duration = try await AVURLAsset(url: movie).load(.duration)
        #expect(duration == CMTime(value: timeline.frames, timescale: manifest.fps))
        #expect(clip.resultTime == CMTime(value: timeline.resultFrame, timescale: manifest.fps))
        guide.update(visibleAndActive: true, allowsMotion: false)
        for (index, stage) in GuideStage.allCases.enumerated() {
            let first = CMTime(value: timeline.stageStarts[index], timescale: manifest.fps)
            let still = CMTime(value: timeline.stillFrames[index], timescale: manifest.fps)
            #expect(guide.stage == stage)
            #expect(clip.startTime(stage) == first)
            #expect(clip.stage(at: first.seconds) == stage)
            if index > 0 {
                #expect(clip.stage(at: first.seconds - 1 / Double(manifest.fps)) == GuideStage.allCases[index - 1])
            }
            #expect(clip.posterTime(stage) == still)
            #expect(clip.stage(at: still.seconds) == stage)
            #expect(guide.showsResult == (still >= clip.resultTime))
            #expect(guide.player == nil)
            guide.advanceStoryboard()
        }
        #expect(guide.stage == .first)
        #expect(!guide.wantsPlayback)
        #expect(guide.player == nil)
    }

    @Test(arguments: GuideClip.allCases)
    func returningFromAStoryboardSeeksToItsDisplayedFrame(_ clip: GuideClip) async throws {
        let guide = GuidePlayback(guideDirectory: guideDirectory)
        guide.select(clip)
        #expect(guide.player == nil)
        guide.update(visibleAndActive: true, allowsMotion: false)
        guide.advanceStoryboard()
        guide.advanceStoryboard()
        #expect(guide.stage == .third)
        #expect(guide.player == nil)

        guide.update(visibleAndActive: true, allowsMotion: true)
        let player = try #require(guide.player)
        try await waitUntil { abs(player.currentTime().seconds - clip.posterTime(.third).seconds) < 0.10 }
        #expect(guide.stage == .third)
        #expect(player.rate == 0)
        guide.update(visibleAndActive: false, allowsMotion: false)
        #expect(guide.player == nil)
        #expect(player.currentItem == nil)

        guide.update(visibleAndActive: true, allowsMotion: true)
        let reopened = try #require(guide.player)
        try await waitUntil { abs(reopened.currentTime().seconds - clip.posterTime(.third).seconds) < 0.10 }
        #expect(!guide.wantsPlayback)
        #expect(reopened.rate == 0)
        guide.update(visibleAndActive: false, allowsMotion: false)
    }

    @Test(arguments: GuideClip.allCases)
    func resultAppearsOnTheRecordedFrameBeforePlaybackEnds(_ clip: GuideClip) async throws {
        let guide = GuidePlayback(guideDirectory: guideDirectory)
        guide.select(clip)
        guide.wantsPlayback = false
        guide.update(visibleAndActive: true, allowsMotion: true)
        defer { guide.update(visibleAndActive: false, allowsMotion: false) }
        let player = try #require(guide.player)
        try await waitUntil { player.currentItem?.status == .readyToPlay }

        await player.seek(to: clip.resultTime - CMTime(value: 1, timescale: 30), toleranceBefore: .zero, toleranceAfter: .zero)
        try await waitUntil { guide.stage == .third }
        #expect(!guide.showsResult)
        await player.seek(to: clip.resultTime, toleranceBefore: .zero, toleranceAfter: .zero)
        try await waitUntil { guide.showsResult }
        #expect(!guide.ended)

        guide.jump(to: .third)
        #expect(!guide.showsResult)
    }

    @Test(arguments: GuideClip.allCases)
    func finishedMovieWaitsForAnExplicitReplayAcrossWindowReentry(_ clip: GuideClip) async throws {
        let guide = GuidePlayback(guideDirectory: guideDirectory)
        guide.select(clip)
        guide.update(visibleAndActive: true, allowsMotion: true)
        let player = try #require(guide.player)
        let item = try #require(player.currentItem)
        try await waitUntil { item.status == .readyToPlay }
        let duration = try await item.asset.load(.duration)
        await player.seek(
            to: duration - CMTime(value: 3, timescale: 30),
            toleranceBefore: .zero, toleranceAfter: .zero)
        try await waitUntil { guide.ended }
        #expect(guide.stage == .third)
        #expect(guide.showsResult)
        #expect(guide.player == nil)

        guide.update(visibleAndActive: false, allowsMotion: false)
        guide.update(visibleAndActive: true, allowsMotion: true)
        #expect(guide.player == nil)
        #expect(!guide.wantsPlayback)
        guide.toggle()
        #expect(guide.stage == .first)
        #expect(guide.wantsPlayback)
        #expect(guide.player != nil)
        guide.update(visibleAndActive: false, allowsMotion: false)
    }

    @Test func switchingVideosReleasesThePreviousPlayerAndRestartsTheSelectedClip() async throws {
        let guide = GuidePlayback(guideDirectory: guideDirectory)
        guide.update(visibleAndActive: true, allowsMotion: true)
        let previous = try #require(guide.player)
        guide.jump(to: .third)
        try await waitUntil { abs(previous.currentTime().seconds - GuideClip.dialog.startTime(.third).seconds) < 0.10 }

        guide.select(.finder)
        let player = try #require(guide.player)
        let asset = try #require(player.currentItem?.asset as? AVURLAsset)
        #expect(asset.url.lastPathComponent == "FinderSearch.mp4")
        #expect(previous.currentItem == nil)
        #expect(guide.stage == .first)
        try await waitUntil { player.currentItem?.status == .readyToPlay }
        guide.jump(to: .second)
        try await waitUntil { abs(player.currentTime().seconds - GuideClip.finder.startTime(.second).seconds) < 0.10 }
        #expect(guide.stage == .second)
        guide.update(visibleAndActive: false, allowsMotion: false)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(25)) }
        try #require(condition(), "The bundled onboarding movie did not reach the expected playback state.")
    }
}
