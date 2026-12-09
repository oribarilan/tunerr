import Foundation
import SwiftData
import Testing

@testable import Common
@testable import Conductor

/// One music Scene's Mix checks: its Tempo, and the layer whose Amount and the layer whose Distance a saved Mix
/// changes.
struct MusicMixCase: Sendable, CustomTestStringConvertible {
    var scene: String
    /// Nil for a Scene with a fixed tempo and no Tempo Dial, as Drift.
    var tempo: MusicMixTempo?
    var amountLayer: String
    /// The Scene file's Distance of the Amount layer, which the saved Mix leaves.
    var amountLayerDistance: Double
    var distanceLayer: String

    var testDescription: String { scene }
}

/// A Scene's Tempo Dial checks: its words, and two Tempos on the Dial.
struct MusicMixTempo: Sendable {
    /// The words at Dial 0, at the Scene's default and at Dial 1.
    var words: [String]
    /// The Tempo for the Remix check, as a Dial value and in BPM.
    var remix: (dial: Double, bpm: Double)
    /// The Tempo a saved Mix keeps, as a Dial value and in BPM.
    var saved: (dial: Double, bpm: Double)
}

private let cases = [
    MusicMixCase(
        scene: "lofi", tempo: MusicMixTempo(words: ["70 BPM", "80 BPM", "90 BPM"], remix: (0.3, 76), saved: (0.1, 72)),
        amountLayer: "keys", amountLayerDistance: 0.4, distanceLayer: "melody"),
    MusicMixCase(
        scene: "lounge",
        tempo: MusicMixTempo(
            words: ["110 BPM", "124 BPM", "140 BPM"], remix: (8.0 / 30, 118), saved: (20.0 / 30, 130)),
        amountLayer: "guitar", amountLayerDistance: 0.25, distanceLayer: "vibes"),
    MusicMixCase(
        scene: "jam",
        tempo: MusicMixTempo(words: ["92 BPM", "100 BPM", "112 BPM"], remix: (4.0 / 20, 96), saved: (16.0 / 20, 108)),
        amountLayer: "clav", amountLayerDistance: 0.3, distanceLayer: "horn"),
    MusicMixCase(
        scene: "kalimba",
        tempo: MusicMixTempo(words: ["66 BPM", "72 BPM", "78 BPM"], remix: (0.25, 69), saved: (0.75, 75)),
        amountLayer: "pad", amountLayerDistance: 0.5, distanceLayer: "answer"),
    MusicMixCase(scene: "drift", amountLayer: "drone", amountLayerDistance: 0.3, distanceLayer: "shimmer"),
]

/// The Scenes with a Tempo Dial. Drift has a fixed tempo and no Dial, so it has no Tempo to read, keep or leave.
private let tempoCases = cases.filter { $0.tempo != nil }

private func conductor(_ scene: String) throws -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: try bundledScene(scene), startTime: 0, generator: SeededGenerator(seed: 2))
}

/// The Scene's defaults, as the player reads them, and a Mix of `tuning` saved and read back from a fresh store.
@MainActor
private func savedAndRestored(_ scene: String, change: (inout SceneTuning) -> Void) throws -> SceneTuning {
    let bundled = try bundledScene(scene)
    let defaults = SceneTuning(
        defaultsOf: bundled,
        controls: SceneConductor(scene: bundled, startTime: 0, generator: SeededGenerator(seed: 1)).controls)
    var tuning = defaults
    change(&tuning)
    let store = Storage.inMemory()
    let saved = MixLibrary(context: store.mainContext).save(
        SceneChanges(tuning, purpose: .relax, defaults: defaults), of: scene, named: "\(scene) mix")
    let mix = try #require(MixLibrary(context: store.mainContext).mix(saved?.id))
    return mix.changes.applied(to: defaults)
}

extension SceneConductor {
    fileprivate mutating func run(from: Double, to: Double) -> [Command] {
        (Int((from * 10).rounded())...Int((to * 10).rounded())).flatMap { advance(to: Double($0) / 10) }
    }

    fileprivate var bpm: Double { musicState?.clock.bpm ?? 0 }
}

@Test(arguments: tempoCases)
func theTempoReadsInBeatsPerMinute(_ test: MusicMixCase) throws {
    let expected = try #require(test.tempo)
    let tempo = try #require(try bundledScene(test.scene).dials.first { $0.id == "tempo" }?.user)

    #expect([0, tempo.initial, 1].map(tempo.valueText) == expected.words)
    #expect(tempo.valueText(expected.remix.dial) == "\(Int(expected.remix.bpm)) BPM")
}

/// Remix moves the levels, the Amounts, the patterns and the Section, not the Tempo or any layer's Distance. A Scene
/// without a Tempo Dial keeps its fixed tempo.
@Test(arguments: cases)
func remixLeavesTheTempoDialAndTheDistances(_ test: MusicMixCase) throws {
    var conductor = try conductor(test.scene)
    let fixed = try #require(try bundledScene(test.scene).music).tempo.lowerBound
    if let tempo = test.tempo { conductor.userDials["tempo"] = tempo.remix.dial }
    let bpm = test.tempo?.remix.bpm ?? fixed
    _ = conductor.run(from: 0, to: 10)
    #expect(abs(conductor.bpm - bpm) < 1e-9)
    let distances = conductor.controls.mapValues { $0[.distance] }
    let dials = conductor.userDials

    _ = conductor.remix()
    _ = conductor.run(from: 10.1, to: 30)

    #expect(conductor.userDials == dials)
    #expect(abs(conductor.bpm - bpm) < 1e-9)
    #expect(conductor.controls.mapValues { $0[.distance] } == distances)
}

/// A saved Mix keeps the Tempo, and the Scene starts at it from the first bar, as the player restores a Mix before its
/// first tick. A Scene with an echo sets it to its steps at that Tempo from the first tick, not from the second bar.
@MainActor
@Test(arguments: tempoCases)
func aSavedMixKeepsItsTempo(_ test: MusicMixCase) throws {
    let saved = try #require(test.tempo).saved
    let restored = try savedAndRestored(test.scene) { $0.userDials["tempo"] = saved.dial }
    var conductor = try conductor(test.scene)
    for (dial, value) in restored.userDials { conductor.userDials[dial] = value }
    let first = conductor.run(from: 0, to: 0)

    #expect(restored.userDials["tempo"] == saved.dial)
    #expect(abs(conductor.bpm - saved.bpm) < 1e-9)
    let music = try #require(try bundledScene(test.scene).music)
    let delays = first.compactMap { if case .setDelay(let seconds) = $0 { seconds } else { nil } }
    let expected = music.delay.map { Double($0.steps) * 60 / saved.bpm / Double(music.stepsPerBeat) }
    #expect(delays.count == (expected == nil ? 0 : 1))
    if let expected, let delay = delays.first { #expect(abs(delay - expected) < 1e-12) }
}

/// A saved Mix keeps each layer's Amount and Distance (design decision 7).
@MainActor
@Test(arguments: cases)
func aSavedMixKeepsAmountAndDistance(_ test: MusicMixCase) throws {
    let restored = try savedAndRestored(test.scene) { tuning in
        tuning.controls[test.amountLayer]?.set(.amount, to: 0.8)
        tuning.controls[test.distanceLayer]?.set(.distance, to: 0.9)
    }

    #expect(restored.controls[test.amountLayer]?[.amount] == 0.8)
    #expect(restored.controls[test.distanceLayer]?[.distance] == 0.9)
    #expect(restored.controls[test.amountLayer]?[.distance] == test.amountLayerDistance)
}

/// A restored Kalimba Mix reaches the composer: the pad's Glow, its Amount, is the saved one from the first tick.
@MainActor
@Test func aRestoredKalimbaMixGivesTheComposerItsAmount() throws {
    let restored = try savedAndRestored("kalimba") { $0.controls["pad"]?.set(.amount, to: 0.8) }
    var conductor = try conductor("kalimba")
    for (id, control) in restored.controls { conductor.controls[id] = control }
    _ = conductor.run(from: 0, to: 0)

    let composer = try #require(conductor.musicState?.composer as? KalimbaComposer)
    #expect(composer.mood.amounts["pad"] == 0.8)
}
