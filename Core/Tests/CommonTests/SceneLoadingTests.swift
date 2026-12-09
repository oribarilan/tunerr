import Foundation
import TestSupport
import Testing

@testable import Common

@Test(.needsRecordings) func loadsTheBundledForest() async throws {
    let player = try await ScenePlayer.load(
        file: repo.appending(path: "Resources/Scenes/forest.json"),
        audioFolder: repo.appending(path: "Resources/Audio/forest"))
    #expect(player.scene.id == "forest")
}

@Test func loadsTheBundledNoiseWithoutAnAudioFolder() async throws {
    let player = try await ScenePlayer.load(
        file: repo.appending(path: "Resources/Scenes/noise.json"),
        audioFolder: repo.appending(path: "Resources/Audio/noise"))
    #expect(player.scene.elements.compactMap(\.sound.noise) == [.white, .pink, .brown])
}
