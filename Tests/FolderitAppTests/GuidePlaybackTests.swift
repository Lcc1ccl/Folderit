import AVFoundation
import Foundation
import Testing

@testable import FolderitApp

@MainActor
struct GuidePlaybackTests {
    private var movieURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("scripts/resources/Guide/FinderToPanel.mp4")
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

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(25)) }
        try #require(condition(), "The bundled onboarding movie did not reach the expected playback state.")
    }
}
