import Foundation
import TestSupport
import Testing

@testable import Common
@testable import Renderer

private func bundledPlayer(_ id: String) async throws -> ScenePlayer {
    try await ScenePlayer.load(
        file: scenesFolder.appending(path: "\(id).json"), audioFolder: repo.appending(path: "Resources/Audio/\(id)"))
}

extension SceneRenderer {
    /// The play and pause fade now, from 0 to 1.
    var playFade: Double { playLevel.value(at: time) }

    var bedsLoaded: Bool { beds.values.allSatisfy { bed in bed.slots.contains { $0.loop != nil } } }
}

@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func switchingFromForestToOceanBeachCrossfadesOverFourSecondsAndStopsTheForest() async throws {
    let forest = try await bundledPlayer("forest")
    let ocean = try await bundledPlayer("ocean")
    await forest.setOverallVolume(0)
    await ocean.setOverallVolume(0)
    try await forest.play()
    try await Task.sleep(for: .seconds(1.5))

    let start = ContinuousClock.now
    let takeOver = Task { try await ocean.takeOver(from: forest) }
    while await !ocean.renderer.playing { try await Task.sleep(for: .milliseconds(10)) }
    // The ocean's beds loaded before its fade-in started.
    #expect(await ocean.renderer.bedsLoaded)
    try await Task.sleep(for: .seconds(2))
    let forestMid = await forest.renderer.playFade
    let oceanMid = await ocean.renderer.playFade
    try await takeOver.value

    #expect(abs(forestMid - 0.5) < 0.1)
    #expect(abs(oceanMid - 0.5) < 0.1)
    #expect(forestMid + oceanMid > 0.9)
    #expect(ContinuousClock.now - start >= .seconds(4))
    #expect(await forest.loop == nil)
    #expect(await !forest.renderer.engine.isRunning)
    #expect(await ocean.loop != nil)
    #expect(await ocean.renderer.playFade == 1)
    await ocean.stop()
}
