import AVFoundation
import TestSupport
import Testing

@testable import Common

/// The tests that play a Scene need an output device.
let hasAudioOutput = {
    let engine = AVAudioEngine()
    return withExtendedLifetime(engine) { engine.outputNode.outputFormat(forBus: 0).sampleRate > 0 }
}()

/// The bundled Forest's player, loaded as the app loads it.
func forestPlayer() async throws -> ScenePlayer {
    try await ScenePlayer.load(
        file: scenesFolder.appending(path: "forest.json"), audioFolder: repo.appending(path: "Resources/Audio/forest"))
}

@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func aPlayerStoppedWhileItStartsRunsNoTickLoop() async throws {
    let player = try await forestPlayer()
    await player.setOverallVolume(0)
    // Stop comes while play waits for the renderer, or before play: either way no loop may start.
    let play = Task { try await player.play() }
    await player.stop()
    try await play.value

    #expect(await player.loop == nil)
}

@MainActor
@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func playAndPauseDoNothingWhenTheSceneIsInThatStateAlready() async throws {
    let model = PlayerModel(player: try await forestPlayer())
    model.setOverallVolume(0)
    model.play()
    model.play()
    #expect(model.playing)
    model.pause()
    model.pause()
    #expect(!model.playing)
    await model.stop()
}
