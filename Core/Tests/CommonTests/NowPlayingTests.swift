import MediaPlayer
import TestSupport
import Testing

@testable import Common

@MainActor
private final class FakePlayer: RemoteControlTarget {
    var calls: [String] = []
    func play() { calls.append("play") }
    func pause() { calls.append("pause") }
    func togglePlay() { calls.append("toggle") }
}

@MainActor
@Test func theRemoteCommandsCallThePlayersPlayAndPause() {
    let nowPlaying = NowPlaying()
    let player = FakePlayer()
    nowPlaying.target = player

    #expect(nowPlaying.handle(.play) == .success)
    #expect(nowPlaying.handle(.pause) == .success)
    #expect(nowPlaying.handle(.togglePlayPause) == .success)
    #expect(player.calls == ["play", "pause", "toggle"])
}

@MainActor
@Test func aRemoteCommandWithNoOpenSceneDoesNothing() {
    let nowPlaying = NowPlaying()
    #expect(nowPlaying.handle(.play) == .noActionableNowPlayingItem)
    #expect(nowPlaying.handle(.togglePlayPause) == .noActionableNowPlayingItem)
}

@MainActor
@Test func aCommandFromAnotherThreadRunsOnTheMainThreadAndReturnsItsStatus() async {
    let nowPlaying = NowPlaying()
    #expect(await Task.detached { nowPlaying.handleOnAnyThread(.play) }.value == .noActionableNowPlayingItem)

    let player = FakePlayer()
    nowPlaying.target = player
    #expect(await Task.detached { nowPlaying.handleOnAnyThread(.pause) }.value == .success)
    #expect(nowPlaying.handleOnAnyThread(.play) == .success)
    #expect(player.calls == ["pause", "play"])
}

/// Waits up to five seconds for the condition, and returns whether it holds.
@MainActor
private func eventually(_ condition: () -> Bool) async throws -> Bool {
    for _ in 0..<50 where !condition() {
        try await Task.sleep(for: .milliseconds(100))
    }
    return condition()
}

extension SystemNowPlaying {
    @Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
    func theLockScreenShowsTheSceneFromItsFirstPlayUntilItIsReleased() async throws {
        let nowPlaying = NowPlaying()
        let model = PlayerModel(player: try await forestPlayer())
        model.setOverallVolume(0)
        let info = MPNowPlayingInfoCenter.default()
        let commands = MPRemoteCommandCenter.shared()

        nowPlaying.attach(model, look: .light)
        try await Task.sleep(for: .milliseconds(200))
        // Opening a Scene leaves the play and pause keys with another app.
        #expect(!nowPlaying.published)
        #expect(info.nowPlayingInfo == nil)

        model.play()
        #expect(try await eventually { info.nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1 })
        #expect(info.nowPlayingInfo?[MPMediaItemPropertyTitle] as? String == "Forest")
        #expect(info.nowPlayingInfo?[MPMediaItemPropertyArtwork] != nil)
        #expect(info.playbackState == .playing)
        #expect(commands.playCommand.isEnabled && commands.pauseCommand.isEnabled)
        #expect(commands.togglePlayPauseCommand.isEnabled)
        #expect(!commands.nextTrackCommand.isEnabled && !commands.changePlaybackPositionCommand.isEnabled)

        model.pause()
        #expect(try await eventually { info.nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0 })
        #expect(info.playbackState == .paused)

        nowPlaying.release(model)
        #expect(info.nowPlayingInfo == nil)
        #expect(!commands.playCommand.isEnabled && !commands.togglePlayPauseCommand.isEnabled)
        #expect(nowPlaying.handle(.play) == .noActionableNowPlayingItem)
        await model.stop()
    }
}

@MainActor
@Test func releasingAnotherSceneKeepsTheOpenOne() {
    let nowPlaying = NowPlaying()
    let player = FakePlayer()
    nowPlaying.target = player
    nowPlaying.release(FakePlayer())
    #expect(nowPlaying.target === player)
}

@MainActor
@Test func theNowPlayingInfoShowsTheSceneTitleTheAppAndThePlaybackRate() {
    let playing = NowPlaying.info(title: "Forest", artwork: nil, playing: true)
    #expect(playing[MPMediaItemPropertyTitle] as? String == "Forest")
    #expect(playing[MPMediaItemPropertyArtist] as? String == "Tunerr")
    #expect(playing[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1)
    #expect(playing[MPNowPlayingInfoPropertyIsLiveStream] as? Bool == true)

    let paused = NowPlaying.info(title: "Forest", artwork: nil, playing: false)
    #expect(paused[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0)
}

@MainActor
@Test func theNowPlayingInfoCarriesTheScenesRenderedArt() throws {
    let settings = try SceneArtSettings.load(file: scenesFolder.appending(path: "forest.json"))
    let artwork = try #require(
        NowPlaying.artwork(of: SceneArt(settings: settings, purpose: .relax, look: .light)))
    #expect(artwork.bounds.size == NowPlaying.artSize)
    let info = NowPlaying.info(title: "Forest", artwork: artwork, playing: true)
    #expect(info[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork === artwork)
}
