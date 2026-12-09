import Foundation
import Testing

@testable import Conductor

/// A composer that writes `output(window)` once, in the first window that contains `time`.
private func composer(at time: Double, _ output: @escaping @Sendable () -> ComposerOutput) -> StubComposer {
    StubComposer { context in context.window.contains(time) ? output() : ComposerOutput(notes: []) }
}

private func conductor(_ composer: StubComposer, scene: Scene = musicScene()) -> SceneConductor<SeededGenerator> {
    var conductor = SceneConductor(
        scene: scene, startTime: 0, generator: SeededGenerator(seed: 1), purpose: .relax, composer: composer)
    conductor.levelMovementDb = 0
    return conductor
}

private func note(
    voice: String = "keys", time: Double = 0.5, release: Double? = nil, hold: Hold? = nil, offset: Double = 0
) -> Note {
    Note(
        layer: "keys", voice: voice, midi: 60, velocity: 1, time: time, release: release, hold: hold,
        distanceOffset: offset)
}

/// What a test composer writes next, which the test changes between ticks.
private final class Next<Value: Sendable>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

extension [Command] {
    fileprivate var releases: [Command] { filter { if case .releaseHeld = $0 { true } else { false } } }
    fileprivate var noteGains: [Command] { filter { if case .setNoteGain = $0 { true } else { false } } }
    fileprivate var heldDistances: [Double] {
        compactMap { if case .setHeldDistance(_, let distance) = $0 { distance } else { nil } }
    }
}

@Test func heldNotesBecomePlaysWithTheirHold() {
    let hold = Hold(fadeIn: 10, fadeOut: 5)
    var conductor = conductor(
        composer(at: 0.5) { ComposerOutput(notes: [note(hold: hold), note(time: 0.6)]) })
    let plays = conductor.advance(to: 0).plays

    #expect(plays.map(\.hold) == [hold, nil])
}

@Test func aHeldNoteIsSentAtVolumeZeroAndAShortNoteIsNot() {
    let hold = Hold(fadeIn: 10, fadeOut: 5)
    var conductor = conductor(
        composer(at: 0.5) { ComposerOutput(notes: [note(hold: hold), note(time: 0.6)]) })
    conductor.controls["keys"]?.set(.volume, to: 0)
    let plays = conductor.advance(to: 0).plays

    #expect(plays.map(\.hold) == [hold])
}

@Test func releasesBecomeReleaseHeldCommandsInTimeOrder() {
    var conductor = conductor(
        composer(at: 0.5) {
            ComposerOutput(
                notes: [],
                releases: [
                    HeldRelease(layer: "keys", time: 9), HeldRelease(layer: "keys", time: 3),
                ])
        })
    let commands = conductor.run(to: 2)

    #expect(
        commands.releases == [
            .releaseHeld(element: "keys", time: 3), .releaseHeld(element: "keys", time: 9),
        ])
}

@Test func aLayerToneBecomesSetToneOnlyWhenItMovesByOnePercent() {
    let tone = Next(1000.0)
    let composer = StubComposer { _ in ComposerOutput(notes: [], tones: ["keys": tone.value]) }
    var conductor = conductor(composer)
    var cutoffs: [Double] = []
    for (index, next) in [1000, 1005, 1011, 1011, 1500].enumerated() {
        tone.value = Double(next)
        cutoffs += conductor.advance(to: Double(index) * 0.1).cutoffs(of: "keys")
    }

    #expect(cutoffs == [1000, 1011, 1500])
}

@Test func aLayerGainBecomesSetNoteGainOnlyWhenItChanges() {
    let gains = Next<[LayerGain]>([])
    let composer = StubComposer { _ in ComposerOutput(notes: [], gains: gains.value) }
    var conductor = conductor(composer)
    var commands: [Command] = []
    func step(_ time: Double, _ next: [LayerGain]) -> [Command] {
        gains.value = next
        return conductor.advance(to: time)
    }
    let base = conductor.advance(to: 0).levels(of: "keys").last ?? 0
    commands = step(0.1, [LayerGain(layer: "keys", voice: "kick", gain: 0.5)])
    #expect(commands.noteGains == [.setNoteGain(element: "keys", voice: "kick", gain: 0.5)])
    // The same gain again, and a gain of 1 that was never changed, send nothing.
    commands = step(
        0.2, [LayerGain(layer: "keys", voice: "kick", gain: 0.5), LayerGain(layer: "keys", voice: "keys", gain: 1)])
    #expect(commands.noteGains.isEmpty)
    // The latest gain per voice wins.
    commands = step(
        0.3, [LayerGain(layer: "keys", voice: "kick", gain: 0.2), LayerGain(layer: "keys", voice: "kick", gain: 0.7)])
    #expect(commands.noteGains == [.setNoteGain(element: "keys", voice: "kick", gain: 0.7)])

    // A gain for the whole layer multiplies the Element's level, on the next tick, and only once.
    commands = step(0.4, [LayerGain(layer: "keys", voice: nil, gain: 0.5)])
    commands += conductor.advance(to: 0.5)
    commands += conductor.advance(to: 0.6)
    #expect(commands.noteGains.isEmpty)
    #expect(commands.levels(of: "keys") == [base * 0.5])
}

@Test func aDistanceOffsetAddsToTheElementsDistanceAndClamps() {
    var conductor = conductor(
        composer(at: 0.5) {
            ComposerOutput(notes: [note(offset: 0.3), note(time: 0.6, offset: -0.1), note(time: 0.7, offset: -0.9)])
        })
    conductor.controls["keys"]?.set(.distance, to: 0.9)
    let plays = conductor.advance(to: 0).plays

    #expect(plays.map(\.distance) == [1, 0.8, 0])
}

@Test func aDistanceChangeSendsSetHeldDistanceOnceForEachComposedElement() {
    var conductor = conductor(.everyStep)
    #expect(conductor.run(to: 1).heldDistances.isEmpty)
    conductor.controls["keys"]?.set(.distance, to: 0.8)
    let commands = conductor.run(from: 1.1, to: 3)

    #expect(commands.heldDistances == [0.8])
}

@Test func aReleaseComesBeforeANewHeldNoteAtTheSameTime() {
    var conductor = conductor(
        composer(at: 0.5) {
            ComposerOutput(
                notes: [note(hold: Hold(fadeIn: 10, fadeOut: 5))], releases: [HeldRelease(layer: "keys", time: 0.5)])
        })
    let commands = conductor.advance(to: 0)

    let release = commands.firstIndex { if case .releaseHeld = $0 { true } else { false } }
    let play = commands.firstIndex { if case .play = $0 { true } else { false } }
    #expect(release != nil && play != nil && release! < play!)
}

@Test func aVoiceGainThatEasesByLessThanOnePercentSendsNothing() {
    let gains = Next<[LayerGain]>([LayerGain(layer: "keys", voice: "kick", gain: 0.5)])
    let composer = StubComposer { _ in ComposerOutput(notes: [], gains: gains.value) }
    var conductor = conductor(composer)
    #expect(conductor.advance(to: 0).noteGains.count == 1)
    gains.value = [LayerGain(layer: "keys", voice: "kick", gain: 0.504)]
    #expect(conductor.advance(to: 0.1).noteGains.isEmpty)
    gains.value = [LayerGain(layer: "keys", voice: "kick", gain: 0.51)]
    #expect(conductor.advance(to: 0.2).noteGains == [.setNoteGain(element: "keys", voice: "kick", gain: 0.51)])
}

@Test func aVoiceNamedLikeNoneDoesNotCollideWithTheLayerGain() {
    let gains = Next<[LayerGain]>([
        LayerGain(layer: "keys", voice: "", gain: 0.5), LayerGain(layer: "keys", voice: nil, gain: 0.25),
    ])
    var conductor = conductor(StubComposer { _ in ComposerOutput(notes: [], gains: gains.value) })

    #expect(conductor.advance(to: 0).noteGains == [.setNoteGain(element: "keys", voice: "", gain: 0.5)])
}

@Test func aNotesElementWithoutAnAmountGetsAnAmountOfZeroInTheContext() {
    var conductor = conductor(.everyStep)
    _ = conductor.advance(to: 0)

    #expect(conductor.stubContexts.first?.amounts == ["keys": 0])
}
