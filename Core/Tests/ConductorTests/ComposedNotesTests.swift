import Foundation
import Testing

@testable import Conductor

/// A composer for tests: `write` gives the output for each window, `pick` picks the next Section, and the composer
/// keeps the context of each window it was asked for.
struct StubComposer: Composer {
    var write: @Sendable (ComposerContext) -> ComposerOutput
    var pick: @Sendable (_ section: String, _ candidates: [String]) -> String? = { _, _ in nil }
    var contexts: [ComposerContext] = []
    var windows: [Range<Double>] { contexts.map(\.window) }

    init(write: @escaping @Sendable (ComposerContext) -> ComposerOutput) {
        self.write = write
    }

    mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        contexts.append(context)
        return write(context)
    }

    func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        pick(section, candidates)
    }

    mutating func remix(using generator: inout some RandomNumberGenerator) {}

    /// A "keys" note at MIDI 60 on every step of the window.
    static let everyStep = StubComposer { context in
        var notes: [Note] = []
        var step = context.clock.step(atOrAfter: context.window.lowerBound)
        while context.clock.time(ofStep: step) < context.window.upperBound {
            notes.append(
                Note(
                    layer: "keys", voice: "keys", midi: 60, velocity: 1, time: context.clock.time(ofStep: step),
                    release: nil))
            step += 1
        }
        return ComposerOutput(notes: notes)
    }
}

/// The conductor starts the clock one tick after its first advance, which these tests make at 0 s.
let firstBarLine = SceneConductor<SeededGenerator>.tickSeconds

/// A music Scene at 80 BPM (Tempo Dial 0.5 of 70...90) with no swing: keys at MIDI 60 and 64, and an unpitched kick.
func musicScene(beatsPerBar: Int = 4) -> Scene {
    let keys = SceneElement(
        id: "keys", name: "Keys",
        sound: Sound(
            variants: [60, 64].map { (midi: Int) in
                Variant(
                    source: "keys\(midi)", clips: [Clip(file: "keys\(midi).caf", duration: 2)], midi: midi,
                    voice: "keys")
            } + [Variant(source: "kick", clips: [Clip(file: "kick.caf", duration: 0.5)], voice: "kick")]),
        timing: .composed,
        controls: Controls(
            volume: Control(label: "Volume", initial: 0.7), distance: Control(label: "Distance", initial: 0.4)),
        tremolo: Tremolo(rate: 3.4, depth: 0.12), delaySend: 0.3)
    return Scene(
        id: "music", title: "Music", start: "groove",
        dials: [Dial(id: "tempo", label: "Tempo", user: Control(label: "Tempo", initial: 0.5))],
        sections: [Section(id: "groove", label: "Groove", dialTargets: [:], next: ["groove"], bars: 16, energy: 0.6)],
        elements: [keys],
        music: MusicSetup(
            composer: "stub", tempo: 70...90, tempoDial: "tempo", stepsPerBeat: 4, beatsPerBar: beatsPerBar, swing: 0,
            delay: DelaySetup(steps: 3, feedback: 0.35, cutoff: 2200),
            distance: MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800)))
}

private func musicConductor(
    _ composer: StubComposer = .everyStep, scene: Scene = musicScene()
) -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: 1), purpose: .relax, composer: composer)
}

extension SceneConductor {
    var stubContexts: [ComposerContext] { (musicState?.composer as? StubComposer)?.contexts ?? [] }
    var stubWindows: [Range<Double>] { stubContexts.map(\.window) }
}

extension [Command] {
    var delays: [Double] { compactMap { if case .setDelay(let seconds) = $0 { seconds } else { nil } } }
    var busTones: [Double] { compactMap { if case .setBusTone(let cutoff, _) = $0 { cutoff } else { nil } } }
    var busToneTimes: [Double] { compactMap { if case .setBusTone(_, let time) = $0 { time } else { nil } } }
    var wobbles: [Command] { filter { if case .setWobble = $0 { true } else { false } } }
}

@Test func notesOfTheWindowBecomeEventPlaysWithTheNearestPitchAndRate() throws {
    // The notes come out of order; the plays come sorted by time.
    let composer = StubComposer { context in
        guard context.window.contains(0.5) else { return ComposerOutput(notes: []) }
        let keys = [61, 62, 63].enumerated().map { index, midi in
            Note(
                layer: "keys", voice: "keys", midi: midi, velocity: 0.8, time: 0.5 + Double(index) / 10,
                release: 0.9 + Double(index) / 10, pan: 0.3)
        }
        let kick = Note(layer: "keys", voice: "kick", midi: nil, velocity: 0.5, time: 0.55, release: nil)
        return ComposerOutput(notes: (keys + [kick]).reversed())
    }
    var conductor = musicConductor(composer)
    let plays = conductor.advance(to: 0).plays

    #expect(plays.map(\.time) == [0.5, 0.55, 0.6, 0.7])
    #expect(plays.map(\.variant) == [0, 2, 0, 1])
    let rates = [pow(2, 1.0 / 12), 1, pow(2, 2.0 / 12), pow(2, -1.0 / 12)]
    #expect(zip(plays.map(\.rate), rates).allSatisfy { abs($0 - $1) < 1e-12 })
    #expect(plays.map(\.release) == [0.9, nil, 1.0, 1.1])
    #expect(plays.map(\.level) == [0.8, 0.5, 0.8, 0.8])
    #expect(plays.map(\.pan) == [0.3, 0, 0.3, 0.3])
    #expect(plays.allSatisfy { $0.element == "keys" && $0.clip == 0 && $0.distance == 0.4 })
}

@Test(arguments: [(4, 6.0), (1, 5.75)])
func theWindowReachesOneBarOrOneSecondAhead(beatsPerBar: Int, end: Double) {
    var conductor = musicConductor(scene: musicScene(beatsPerBar: beatsPerBar))
    _ = conductor.run(to: 5)
    let windows = conductor.stubWindows

    #expect(windows.last?.upperBound == end)
    #expect(windows.first?.lowerBound == firstBarLine)
    #expect(zip(windows, windows.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
}

@Test func noNoteIsInThePastWhenTicksComeLate() {
    var conductor = musicConductor()
    var steps: [Int] = []
    for jump in 0...100 {
        let time = Double(jump) * 0.6
        let plays = conductor.advance(to: time).plays
        #expect(plays.allSatisfy { $0.time >= time }, "\(time)")
        steps += plays.map { Int((($0.time - firstBarLine) / 0.1875).rounded()) }
    }

    #expect(steps.count > 300)
    #expect(steps == Array(0..<steps.count))
}

@Test func aClockJumpStartsTheWindowAtTheNewTime() {
    var conductor = musicConductor()
    _ = conductor.advance(to: 5)
    let plays = conductor.advance(to: 60).plays

    #expect(!plays.isEmpty)
    #expect(plays.allSatisfy { $0.time >= 60 })
}

/// The Dial moves at `dialTime`. Early in a bar the next bar takes the new tempo; once the composed window has
/// reached the next bar line, the bar after it does. A Dial value outside 0...1 counts as its nearest end.
@Test(arguments: [(0.5, 1.0, 3.1), (2.5, 1.0, 6.1), (0.5, 3.0, 3.1)])
func theTempoDialSetsTheClockAtTheNextBar(dialTime: Double, dial: Double, change: Double) {
    var conductor = musicConductor()
    var plays = conductor.run(to: dialTime).plays
    conductor.userDials["tempo"] = dial
    plays += conductor.run(from: dialTime + 0.1, to: change + 3).plays
    let times = plays.map(\.time)

    #expect(times.contains { abs($0 - change) < 1e-9 })
    #expect(times.last ?? 0 > change + 2)
    for (time, next) in zip(times, times.dropFirst()) {
        let step = time < change - 1e-9 ? 0.1875 : 60.0 / 90 / 4
        #expect(abs(next - time - step) < 1e-9, "\(time)")
    }
}

@Test func composedLayersGetTheirTremoloAndTheSceneItsDelayOnStart() {
    var conductor = musicConductor()
    let first = conductor.advance(to: 0)
    conductor.userDials["tempo"] = 1
    let rest = conductor.run(from: 0.1, to: 3)
    let barLine = conductor.advance(to: 3.1)

    #expect(first.wobbles == [.setWobble(element: "keys", rate: 3.4, depth: 0.12)])
    #expect(first.delays == [3 * 0.1875])
    #expect(rest.wobbles.isEmpty && rest.delays.isEmpty)
    #expect(barLine.delays == [3 * (60.0 / 90 / 4)])
}

@Test func aSceneWithoutMusicGetsNoMusicCommands() {
    var conductor = conductor()
    let commands = conductor.run(to: 30)

    #expect(commands.wobbles.isEmpty && commands.delays.isEmpty && commands.busTones.isEmpty)
}

/// The tone belongs to the last bar that the window reaches, and its time is that bar's line.
@Test func aBusToneFromTheComposerBecomesACommandOnceItChangesWithItsBarLine() {
    let secondBar = firstBarLine + 3
    let composer = StubComposer { context in
        ComposerOutput(notes: [], busTone: context.window.upperBound > secondBar ? 3000 : 5000)
    }
    var conductor = musicConductor(composer)
    let commands = conductor.run(to: 4)

    #expect(commands.busTones == [5000, 3000])
    #expect(zip(commands.busToneTimes, [firstBarLine, secondBar]).allSatisfy { abs($0 - $1) < 1e-9 })
}

@Test func aMusicSceneWithAnUnknownComposerPlaysNoNotes() {
    var scene = musicScene()
    scene.music?.composer = "unknown"
    var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: 1))

    #expect(conductor.run(to: 10).plays.isEmpty)
}

/// The clock places steps only up to the end of the bar after the current one. With one beat per bar, a faster next
/// bar ends before one bar of the current tempo has passed. The tempo changes after the first tick, which starts the
/// first bar at the tempo set before it.
@Test func theWindowStopsAtTheEndOfTheNextBar() throws {
    var conductor = musicConductor(scene: musicScene(beatsPerBar: 1))
    _ = conductor.run(to: 0)
    conductor.userDials["tempo"] = 1
    _ = conductor.run(to: 0.8)
    let end = try #require(conductor.stubWindows.last?.upperBound)

    #expect(abs(end - (firstBarLine + 0.75 + 4 * (60.0 / 90 / 4))) < 1e-9)
}
