import Testing

@testable import Conductor

/// The Lofi Sections with the prototype's bars and energies (`prototypes/music/lofi.html`, SECTIONS).
private let sections: [String: Section] = Dictionary(
    uniqueKeysWithValues: [
        ("intro", 8, 0.2), ("groove", 16, 0.5), ("variation", 16, 0.6), ("breakdown", 8, 0.25), ("back", 16, 0.65),
        ("drift", 8, 0.1),
    ].map { id, bars, energy in
        (id, Section(id: id, label: id, dialTargets: [:], next: [], bars: bars, energy: energy))
    })

/// The chord tones of each quality above the root, and the six progressions as (semitones above the key, quality).
private let tones: [String: [Int]] = [
    "maj9": [4, 7, 11, 14], "6/9": [4, 7, 9, 14], "m9": [3, 7, 10, 14], "m11": [3, 5, 10, 14], "m6": [3, 7, 9, 14],
    "9": [4, 7, 10, 14], "13": [4, 9, 10, 14], "7b9": [4, 7, 10, 13], "m7b5": [0, 3, 6, 10],
]
private let progressions: [[(Int, String)]] = [
    [(0, "maj9"), (9, "m9"), (2, "m9"), (7, "13")], [(5, "maj9"), (4, "m9"), (2, "m11"), (0, "maj9")],
    [(5, "maj9"), (5, "m6"), (0, "6/9"), (9, "m9")], [(2, "m9"), (7, "13"), (0, "maj9"), (9, "7b9")],
    [(9, "m9"), (2, "m11"), (7, "9"), (0, "maj9")], [(0, "maj9"), (4, "m7b5"), (9, "7b9"), (2, "m9")],
]

/// Drives a `LofiComposer` as the conductor does: a clock at 80 BPM with swing 0.5 (a bar is 3 s), windows up to
/// 1 s ahead of each tick and never past the end of the next bar, and Sections that follow `plan` (the last one
/// repeats).
private struct LofiRun {
    var composer = LofiComposer()
    var generator: SeededGenerator
    var clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.5, startTime: 0)
    var purpose = Purpose.relax
    var settle = 0.0
    /// How fast the settle rises, per second of the run, up to 1.
    var settlePerSecond = 0.0
    var amounts: [String: Double] = [:]
    var outputs: [(window: Range<Double>, output: ComposerOutput)] = []
    /// The composer's energy after each window.
    var energies: [Double] = []
    var time = 0.0
    private let plan: [Section]
    private var planIndex = 0
    private var sectionEndBar: Int
    private var composedUntil = 0.0

    init(_ plan: [String], seed: UInt64 = 1) {
        self.plan = plan.map { sections[$0]! }
        sectionEndBar = self.plan[0].bars!
        generator = SeededGenerator(seed: seed)
    }

    var notes: [Note] { outputs.flatMap(\.output.notes) }

    mutating func run(bars: Int, tick: Double = 0.25) {
        while clock.bar < bars {
            clock.advance(to: time)
            while clock.bar >= sectionEndBar {
                planIndex += 1
                sectionEndBar += section(planIndex).bars!
            }
            let lastLine = clock.time(ofStep: (clock.bar + 2) * clock.stepsPerBar)
            let start = max(composedUntil, time)
            let end = min(time + min(clock.barSeconds, 1), lastLine)
            if start < end {
                let context = ComposerContext(
                    clock: clock, window: start..<end, section: section(planIndex), sectionEndBar: sectionEndBar,
                    nextSection: section(planIndex + 1), purpose: purpose,
                    settle: min(settle + settlePerSecond * time, 1), amounts: amounts)
                outputs.append((start..<end, composer.compose(context, using: &generator)))
                energies.append(composer.energy)
                composedUntil = end
            }
            time += tick
        }
    }

    private func section(_ index: Int) -> Section { plan[min(index, plan.count - 1)] }
}

/// The bar a note belongs to. A note can start up to 5 ms before its step.
private func bar(of note: Note) -> Int { Int(((note.time + 0.01) / 3).rounded(.down)) }

@Test func theGrooveHasAKickOnTheFirstStepAndSnaresOnFiveAndThirteen() {
    var run = LofiRun(["groove"])
    run.run(bars: 16)
    let notes = run.notes
    for bar in 0..<16 {
        let kicks = notes.filter { $0.voice == "kick" }.map(\.time)
        // The last bar's snare fill plays softer snares from step 13 on (lofi.html:452).
        let snares = notes.filter { $0.voice.hasPrefix("snare") }.map(\.time)
        let step = { (step: Int) in run.clock.time(ofStep: bar * 16 + step) }
        #expect(kicks.contains { abs($0 - step(0)) <= 0.002 }, "bar \(bar)")
        for snare in [4, 12] {
            #expect(snares.contains { $0 - step(snare) >= 0.008 && $0 - step(snare) <= 0.016 }, "bar \(bar)")
        }
    }
}

@Test func theIntroAndTheBreakdownHaveNoDrums() {
    var run = LofiRun(["intro", "breakdown"])
    run.run(bars: 16)
    let layers = Set(run.notes.map(\.layer))
    #expect(layers.isDisjoint(with: ["drums", "hats"]))
    #expect(layers.contains("keys"))
}

@Test func eachBarHasOneChordFromTheScenesProgression() throws {
    var run = LofiRun(["intro", "groove", "variation", "breakdown", "back", "drift"])
    run.run(bars: 72)
    let key = try #require(run.composer.key)
    let chords = progressions.flatMap { $0 }.map { degree, quality in
        Set(tones[quality]!.map { (key + degree + $0) % 12 })
    }
    let keys = Dictionary(grouping: run.notes.filter { $0.voice == "keys" }, by: bar(of:))
    #expect(keys.count > 60)
    for (bar, notes) in keys {
        let pitches = Set(notes.compactMap(\.midi).map { $0 % 12 })
        #expect(chords.contains { pitches.isSubset(of: $0) }, "bar \(bar): \(pitches)")
        #expect(notes.allSatisfy { (50...77).contains($0.midi!) })
    }
}

@Test func theMelodyPlaysOnlyOnOddBars() {
    var run = LofiRun(["variation"])
    run.amounts = ["melody": 1]
    run.run(bars: 32)
    let bars = run.notes.filter { $0.voice == "melody" }.map(bar(of:))
    #expect(bars.count > 10)
    #expect(bars.allSatisfy { $0 % 2 == 1 })
}

@Test func focusKeepsEnergyBetween044And056() {
    var run = LofiRun(["groove", "variation", "groove"])
    run.purpose = .focus
    run.run(bars: 48)
    #expect(run.energies.allSatisfy { (0.44...0.56).contains($0) })
}

@Test func sleepWalksGrooveBreakdownDriftAndStaysInDrift() {
    let composer = LofiComposer()
    let path = [("groove", 0.2), ("groove", 0.5), ("breakdown", 0.9), ("drift", 1.0)].map { section, settle in
        composer.nextSection(
            after: section, candidates: ["groove", "breakdown", "drift"], purpose: .sleep, settle: settle)
    }
    #expect(path == ["groove", "breakdown", "drift", "drift"])
    // Sleep never walks back up the path.
    #expect(composer.nextSection(after: "drift", candidates: ["intro"], purpose: .sleep, settle: 0.2) == "drift")
    // Sleep keeps to the path before it has settled at all, as when it starts.
    #expect(
        composer.nextSection(after: "groove", candidates: ["groove", "breakdown"], purpose: .sleep, settle: 0)
            == "groove")
    // With Relax and Focus the conductor picks, also while the settle falls back after Sleep.
    for purpose in [Purpose.relax, .focus] {
        #expect(
            composer.nextSection(after: "groove", candidates: ["groove", "variation"], purpose: purpose, settle: 0.5)
                == nil)
    }
}

@Test(arguments: [(0.5, true), (0.61, false), (0.9, false)])
func theMelodyStopsWhenSettlePassesSixTenths(settle: Double, plays: Bool) {
    var run = LofiRun(["breakdown"])
    run.purpose = .sleep
    run.settle = settle
    run.amounts = ["melody": 1]
    run.run(bars: 32)
    #expect(run.notes.contains { $0.voice == "melody" } == plays)
}

@Test func notesStayInsideTheWindowAndInTimeOrder() {
    var run = LofiRun(["groove", "variation"])
    run.run(bars: 6, tick: 0.37)
    run.time += 7.3
    run.run(bars: 20, tick: 0.29)
    #expect(run.notes.count > 300, "\(run.notes.count)")
    for (window, output) in run.outputs {
        #expect(output.notes.allSatisfy { window.contains($0.time) })
        #expect(zip(output.notes, output.notes.dropFirst()).allSatisfy { $0.time <= $1.time })
    }
}

@Test func remixChangesThePatternsButNotTheKey() throws {
    var run = LofiRun(["groove"], seed: 7)
    run.run(bars: 4)
    let key = try #require(run.composer.key)
    let patterns = run.composer.patterns
    run.composer.remix(using: &run.generator)
    #expect(run.composer.key == key)
    #expect(run.composer.patterns != patterns)
}

@Test func theBusToneFollowsTheEnergyAndDarkensWithSleep() throws {
    var run = LofiRun(["groove"])
    run.run(bars: 4)
    let tone = try #require(run.outputs.last?.output.busTone)
    #expect(abs(tone - (3800 + 5200 * run.composer.energy)) <= 0.5)

    var sleep = LofiRun(["groove"])
    sleep.purpose = .sleep
    sleep.settle = 1
    sleep.run(bars: 4)
    let dark = try #require(sleep.outputs.last?.output.busTone)
    #expect(abs(dark - (3800 + 5200 * sleep.composer.energy) * 0.55) <= 0.5)
}

@Test func ringingNotesReleaseAfterTheirTailAndDrumsRingOut() {
    // Focus, because in Relax a part sits out a Section now and then.
    var run = LofiRun(["variation"])
    run.purpose = .focus
    run.amounts = ["melody": 1]
    run.run(bars: 16)
    let notes = run.notes
    for voice in ["keys", "bass", "melody"] {
        let ringing = notes.filter { $0.voice == voice }
        #expect(!ringing.isEmpty)
        #expect(ringing.allSatisfy { ($0.release ?? 0) > $0.time }, "\(voice)")
    }
    #expect(notes.filter { ["kick", "snare", "hat", "pop"].contains($0.voice) }.allSatisfy { $0.release == nil })
}

@Test func theVinylAmountSetsHowOftenThePopsPlay() {
    let pops = { (amount: Double) -> Int in
        var run = LofiRun(["groove"])
        run.amounts = ["vinyl": amount]
        run.run(bars: 16)
        return run.notes.filter { $0.voice == "pop" }.count
    }
    #expect(pops(1) > pops(0) * 3)
}

@Test func theLofiComposerIsRegistered() {
    #expect(Composers.make(id: "lofi") is LofiComposer)
}

@Test func sleepNeverRaisesTheEnergy() {
    // The back Section's Sleep target starts near 0.5, above the starting energy of 0.2.
    var run = LofiRun(["back"])
    run.purpose = .sleep
    run.settlePerSecond = 1.0 / 120
    run.run(bars: 32)
    #expect(run.energies.count > 90)
    #expect(zip(run.energies, run.energies.dropFirst()).allSatisfy { $1 <= $0 })
}

@Test func theNotesDoNotDependOnTheWindowSize() {
    let notes = { (tick: Double) -> [Note] in
        var run = LofiRun(["groove", "variation"], seed: 3)
        run.run(bars: 24, tick: tick)
        // The last bar may be cut off at a different place.
        return run.notes.filter { $0.time < 69 }.sorted {
            (bar(of: $0), $0.voice, $0.midi ?? -1, $0.time) < (bar(of: $1), $1.voice, $1.midi ?? -1, $1.time)
        }
    }
    let fine = notes(0.1)
    let coarse = notes(0.6)
    #expect(fine.count > 300, "\(fine.count)")
    #expect(fine.count == coarse.count)
    for (a, b) in zip(fine, coarse) {
        #expect(a.voice == b.voice && a.midi == b.midi && a.velocity == b.velocity, "\(a) \(b)")
        #expect(abs(a.time - b.time) <= 0.005, "\(a) \(b)")
    }
}

/// A ringing note fades one release time constant after the prototype's note-off, so it does not ring into the next
/// hit of its layer: bass 0.06 s (lofi.html:402), keys 0.15 s (lofi.html:389), melody 0.2 s (lofi.html:410).
@Test(arguments: [1, 2, 3] as [UInt64])
func aRingingNoteFadesOneTimeConstantAfterItsNoteOff(seed: UInt64) {
    // Focus, so that no part sits out and the bass plays step 0 of every bar.
    var run = LofiRun(["variation"], seed: seed)
    run.purpose = .focus
    run.amounts = ["melody": 1]
    run.run(bars: 16)
    let step = run.clock.stepSeconds
    // The note-off counts unswung steps. Swing (up to 0.062 s) and jitter (up to 0.01 s) stay under half a step, so
    // rounding a time difference to steps finds the count.
    let steps = { (seconds: Double) in Int((seconds / step).rounded()) }
    let bass = run.notes.filter { $0.voice == "bass" }.sorted { $0.time < $1.time }
    #expect(bass.count >= 16)
    // A bass note holds 0.9 of the steps to its next hit, at most 6 (lofi.html:463).
    for (note, next) in zip(bass, bass.dropFirst()) {
        let held = 0.9 * Double(min(6, steps(next.time - note.time))) * step
        #expect(abs(note.release! - (note.time + held + 0.06 - 0.03)) <= 0.01, "\(note) \(next)")
    }
    // A melody note lasts 0.9 of the steps to the next note of the motif, or up to 6 steps for the last one in the bar
    // (lofi.html:295, 464).
    let melody = Dictionary(grouping: run.notes.filter { $0.voice == "melody" }, by: bar(of:))
    #expect(melody.values.joined().count > 10)
    for (bar, notes) in melody {
        let notes = notes.sorted { $0.time < $1.time }
        for (index, note) in notes.enumerated() {
            let slot = steps(note.time - Double(bar) * run.clock.barSeconds)
            let end = index + 1 < notes.count ? slot + steps(notes[index + 1].time - note.time) : min(16, slot + 6)
            let length = 0.9 * Double(end - slot) * step
            #expect(abs(note.release! - (note.time + length + 0.2 - 0.03)) <= 0.01, "\(note)")
        }
    }
    let keys = run.notes.filter { $0.voice == "keys" }.sorted { $0.time < $1.time }
    #expect(keys.count > 60)
    // A keys chord holds until the next hit plus 0.05 s (lofi.html:459). A rolled note starts up to 0.06 s after its
    // step, and a swung step moves the next hit by up to 0.062 s.
    for note in keys {
        guard let next = keys.first(where: { $0.time > note.time + 0.07 }) else { continue }
        #expect(note.release! <= next.time + 0.06 + 0.062 + 0.05 + 0.15 - 0.03, "\(note) \(next.time)")
    }
}
