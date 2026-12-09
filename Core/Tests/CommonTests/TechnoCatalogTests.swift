import Conductor
import SwiftData
import Testing

@testable import Common
@testable import Conductor

/// Techno's Tempo Dial at 136 BPM and at 124 BPM.
private let tempo136 = 0.8
private let tempo124 = 0.4

private func technoConductor() throws -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: try bundledScene("techno"), startTime: 0, generator: SeededGenerator(seed: 2))
}

extension SceneConductor {
    fileprivate mutating func run(from: Double, to: Double) -> [Command] {
        (Int((from * 10).rounded())...Int((to * 10).rounded())).flatMap { advance(to: Double($0) / 10) }
    }

    fileprivate var bpm: Double? { musicState?.clock.bpm }
}

@Test func technosTempoReadsInBeatsPerMinute() throws {
    let tempo = try #require(try bundledScene("techno").dials.first { $0.id == "tempo" }?.user)

    #expect([0, 1].map(tempo.valueText) == ["112 BPM", "142 BPM"])
    #expect(tempo.valueText(tempo.initial) == "126 BPM")
    #expect(tempo.valueText(tempo136) == "136 BPM")
}

@Test func technoIsNotInTheSleepStreamAndSaysWhy() throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    let techno = try #require(catalog.scene("techno"))

    #expect(techno.kind == .music)
    #expect(techno.unfitReason(.sleep) == "Too driving to fall asleep to")
    #expect(techno.unfitReason(.relax) == nil && techno.unfitReason(.focus) == nil)
    #expect(!ListenStream.scenes(for: .sleep, in: catalog.scenes).contains { $0.id == "techno" })
    #expect(ListenStream.scenes(for: .relax, in: catalog.scenes).contains { $0.id == "techno" })
    #expect(ListenStream.scenes(for: .focus, in: catalog.scenes).contains { $0.id == "techno" })
}

/// Remix moves the Volumes and the Section, not the Tempo.
@Test func remixLeavesTechnosTempo() throws {
    var conductor = try technoConductor()
    conductor.userDials["tempo"] = tempo136
    _ = conductor.run(from: 0, to: 10)
    #expect(conductor.bpm == 136)

    _ = conductor.remix()
    _ = conductor.run(from: 10.1, to: 30)

    #expect(conductor.userDials["tempo"] == tempo136)
    #expect(conductor.bpm == 136)
}

/// A saved Mix keeps the Tempo, and the Scene starts at it from the first bar, as the player restores a Mix before
/// its first tick.
@MainActor
@Test func aSavedTechnoMixKeepsItsTempo() throws {
    let scene = try bundledScene("techno")
    let defaults = SceneTuning(
        defaultsOf: scene,
        controls: SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: 1)).controls)
    var tuning = defaults
    tuning.userDials["tempo"] = tempo124
    let store = Storage.inMemory()
    let saved = MixLibrary(context: store.mainContext).save(
        SceneChanges(tuning, purpose: .relax, defaults: defaults), of: "techno", named: "Techno 2")
    let mix = try #require(MixLibrary(context: store.mainContext).mix(saved?.id))

    let restored = mix.changes.applied(to: defaults)
    var conductor = try technoConductor()
    for (dial, value) in restored.userDials { conductor.userDials[dial] = value }
    _ = conductor.run(from: 0, to: 0)

    #expect(restored.userDials["tempo"] == tempo124)
    #expect(conductor.bpm == 124)
}
