import Conductor
import Foundation
import SwiftData
import Testing

@testable import Common

/// A history in memory where Rain storm played often, Forest twice, Campfire and Noise once each, and the other
/// Scenes never.
@MainActor
private func sampleHistory() -> (ModelContainer, PlayHistory) {
    let container = Storage.inMemory()
    let history = PlayHistory(context: container.mainContext)
    let sessions: [(String, Purpose)] = [
        ("rain", .sleep), ("rain", .sleep), ("rain", .relax), ("rain", .sleep), ("forest", .relax),
        ("forest", .focus), ("campfire", .relax), ("noise", .sleep),
    ]
    for (index, (scene, purpose)) in sessions.enumerated() {
        _ = history.record(
            scene: scene, purpose: purpose, kind: .nature, at: Date(timeIntervalSinceReferenceDate: Double(index)))
    }
    return (container, history)
}

@MainActor
private func sleepStream() throws -> [SceneSummary] {
    ListenStream.scenes(for: .sleep, in: try SceneCatalog(folder: scenesFolder).scenes)
}

@MainActor
@Test func surpriseUnderSleepStartsASceneThatFitsSleepAndPlayedLeast() throws {
    let (store, history) = sampleHistory()
    defer { withExtendedLifetime(store) {} }
    let stream = try sleepStream()
    var generator = SeededGenerator(seed: 42)
    var picks = Set<String>()
    for _ in 0..<200 {
        picks.insert(try #require(history.surprise(from: stream, using: &generator)).id)
    }
    // Every pick fits Sleep and never played, and over 200 picks each such Scene comes up.
    #expect(picks == Set(stream.map(\.id)).subtracting(history.playCounts.keys))
}

@MainActor
@Test func surpriseIsTheSameForTheSameSeed() throws {
    let (store, history) = sampleHistory()
    defer { withExtendedLifetime(store) {} }
    let stream = try sleepStream()
    var first = SeededGenerator(seed: 7)
    var second = SeededGenerator(seed: 7)
    #expect(history.surprise(from: stream, using: &first)?.id == history.surprise(from: stream, using: &second)?.id)
}

@MainActor
@Test func whenEverySceneHasPlayedSurprisePicksAmongTheLeastPlayed() {
    var generator = SeededGenerator(seed: 1)
    let counts = ["forest": 3, "rain": 1, "noise": 1]
    for _ in 0..<50 {
        let pick = SurprisePick.choose(from: ["forest", "rain", "noise"], playCounts: counts, using: &generator)
        #expect(pick == "rain" || pick == "noise")
    }
    #expect(SurprisePick.choose(from: [], playCounts: counts, using: &generator) == nil)
}

@MainActor
@Test func theLastPickIsTheLatestSessionWithThePurpose() {
    let (store, history) = sampleHistory()
    defer { withExtendedLifetime(store) {} }
    #expect(history.lastPick(for: .relax)?.sceneID == "campfire")
    #expect(history.lastPick(for: .focus)?.sceneID == "forest")
    #expect(history.lastPick(for: .sleep)?.sceneID == "noise")
    #expect(history.lastPurpose == .sleep)
    #expect(history.playCounts["rain"] == 4)
}

@MainActor
@Test func withNoHistoryThereIsNoLastPick() {
    let store = Storage.inMemory()
    let history = PlayHistory(context: store.mainContext)
    #expect(history.lastPick(for: .relax) == nil)
    #expect(history.lastPurpose == nil)
}

@MainActor
@Test func aNewHistoryCountsThePlaysOnlyWhenSurpriseFirstAsksAndAgainAfterAChange() throws {
    let (store, _) = sampleHistory()
    defer { withExtendedLifetime(store) {} }
    let history = PlayHistory(context: store.mainContext)
    // Home makes the history before its first frame: the last Purpose is ready, the counts are not read yet.
    #expect(history.lastPurpose == .sleep)
    #expect(history.countedPlays == nil)

    var generator = SeededGenerator(seed: 3)
    _ = history.surprise(from: try sleepStream(), using: &generator)
    #expect(history.countedPlays?["rain"] == 4)

    _ = history.record(scene: "rain", purpose: .sleep, kind: .nature)
    #expect(history.countedPlays == nil)
    #expect(history.playCounts["rain"] == 5)
}

@MainActor
@Test func surpriseOnTheMusicStreamOfRelaxPicksOnlyTheLeastPlayedMusicScenes() throws {
    let store = Storage.inMemory()
    defer { withExtendedLifetime(store) {} }
    let history = PlayHistory(context: store.mainContext)
    let catalog = try SceneCatalog(folder: scenesFolder).scenes
    let stream = ListenStream.scenes(for: .relax, kind: .music, in: catalog)
    let played = try #require(stream.first).id
    // Forest never played, so a pick from the full stream could be Forest; the Music stream has no Forest.
    for index in 0..<2 {
        _ = history.record(
            scene: played, purpose: .relax, kind: .music, at: Date(timeIntervalSinceReferenceDate: Double(index)))
    }
    var generator = SeededGenerator(seed: 11)
    var picks = Set<String>()
    for _ in 0..<200 {
        picks.insert(try #require(history.surprise(from: stream, using: &generator)).id)
    }

    #expect(picks == Set(stream.map(\.id)).subtracting([played]))
    #expect(catalog.filter { picks.contains($0.id) }.allSatisfy { $0.kind == .music })
}
