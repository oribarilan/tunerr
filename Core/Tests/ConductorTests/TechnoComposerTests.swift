import Foundation
import Testing

@testable import Conductor

/// The Techno Sections with the prototype's bars and energies (`tunerr-techno.html`, lines 159 to 166).
private let sections: [String: Section] = Dictionary(
    uniqueKeysWithValues: [
        ("intro", 16, 0.3), ("groove", 16, 0.55), ("stripped", 16, 0.45), ("lift", 16, 0.72), ("peak", 16, 0.95),
        ("breakdown", 8, 0.2),
    ].map { id, bars, energy in
        (id, Section(id: id, label: id, dialTargets: [:], next: [], bars: bars, energy: energy))
    })

/// The chord roots of `PROG` (141 to 146), by chord index.
private let roots = [33, 33, 29, 38]
private let chordNames = ["am7", "am7", "fmaj7", "dm7"]
private let stepSeconds = 60.0 / 126 / 4

/// Drives a `TechnoComposer` as the conductor does: a clock at 126 BPM with swing 0.12, a compose call every tick with
/// a window up to 1 s ahead and never past the end of the next bar, a Tempo Dial that the clock takes on the next bar
/// line the composed notes have not reached, and Sections that follow `plan` (the last one repeats).
private struct TechnoRun {
    var composer = TechnoComposer()
    var generator: SeededGenerator
    var clock = MusicClock(bpm: 126, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.12, startTime: 0)
    var purpose = Purpose.relax
    var amounts: [String: Double] = [:]
    /// The Tempo Dial.
    var bpm = 126.0
    var outputs: [(window: Range<Double>, output: ComposerOutput)] = []
    /// The composer's patterns, energy and chord index right after it composed each bar.
    var patterns: [Int: [TechnoLayer: [TechnoHit?]]] = [:]
    var energies: [Int: Double] = [:]
    var chords: [Int: Int] = [:]
    /// The time of each bar line, as the clock placed it when it reached the bar.
    var lines: [Int: Double] = [:]
    var time = 0.0
    private var tempo = 126.0
    private let plan: [Section]
    private var planIndex = 0
    private var sectionEndBar: Int
    private var composedUntil = 0.0

    init(_ plan: [String], seed: UInt64 = 1, energy: Double? = nil) {
        self.plan = plan.map { id in
            var section = sections[id]!
            section.energy = energy ?? section.energy
            return section
        }
        sectionEndBar = self.plan[0].bars!
        generator = SeededGenerator(seed: seed)
    }

    var notes: [Note] { outputs.flatMap(\.output.notes) }

    mutating func run(bars: Int, tick: Double = 0.05) { run(toStep: bars * 16, tick: tick) }

    /// Runs until the time of the step, counted from step 0 at the start.
    mutating func run(toStep step: Int, tick: Double = 0.05) {
        while clock.bar < step / 16 || time < clock.time(ofStep: step) {
            tickOnce()
            time += tick
        }
    }

    /// One tick whose window ends exactly on the bar's line. The bar must be the one after the clock's bar.
    mutating func tick(endingOnLineOf bar: Int, tick: Double = 0.05) {
        // The line is between 32 and 64 s, so taking 1 off and adding it back is exact.
        time = clock.time(ofStep: bar * 16) - 1
        tickOnce()
        time += tick
    }

    /// The 126 BPM clock of the run, for the time of a step. Valid while the run keeps its tempo.
    var clock126: MusicClock { MusicClock(bpm: 126, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.12, startTime: 0) }

    /// Moves the time to the step in one tick, as when the app comes back from the background.
    mutating func jump(toStep step: Int) {
        time = clock.time(ofStep: step)
        tickOnce()
        time += 0.05
    }

    /// Ends the Section on the first bar line at or after the composed notes, as the conductor does for Remix, and
    /// remixes the composer.
    mutating func remix() {
        let step = clock.step(atOrAfter: composedUntil)
        sectionEndBar = min(sectionEndBar, (step + 15) / 16)
        composer.remix(using: &generator)
    }

    private mutating func tickOnce() {
        clock.advance(to: time)
        lines[clock.bar] = lines[clock.bar] ?? clock.time(ofStep: clock.bar * 16)
        while clock.bar >= sectionEndBar {
            planIndex += 1
            sectionEndBar += section(planIndex).bars!
        }
        // As the conductor's `applyTempo`: once the composed notes reach the next bar line, the tempo waits.
        if bpm != tempo, composedUntil <= clock.time(ofStep: (clock.bar + 1) * 16) {
            clock.setTempo(bpm)
            tempo = bpm
        }
        let lastLine = clock.time(ofStep: (clock.bar + 2) * 16)
        let start = max(composedUntil, time)
        let end = min(time + min(clock.barSeconds, 1), lastLine)
        guard start < end else { return }
        let context = ComposerContext(
            clock: clock, window: start..<end, section: section(planIndex), sectionEndBar: sectionEndBar,
            nextSection: section(planIndex + 1), purpose: purpose, settle: 0, amounts: amounts)
        let before = composer.nextBar
        outputs.append((start..<end, composer.compose(context, using: &generator)))
        composedUntil = end
        if composer.nextBar != before {
            let bar = composer.nextBar - 1
            patterns[bar] = composer.patterns
            energies[bar] = composer.energy
            chords[bar] = composer.chordIndex
        }
    }

    private func section(_ index: Int) -> Section { plan[min(index, plan.count - 1)] }
}

/// The step of a note at 126 BPM. Swing (9 ms) and jitter (2 ms) stay far under half a step.
private func step(of note: Note) -> Int { Int((note.time / stepSeconds).rounded()) }
private func barIndex(of note: Note) -> Int { step(of: note) / 16 }
private func steps(_ notes: [Note], layer: String, bar: Int) -> [Int] {
    notes.filter { $0.layer == layer && barIndex(of: $0) == bar }.map { step(of: $0) % 16 }.sorted()
}

private func nearest(_ value: Double, in steps: [Double]) -> Int {
    steps.indices.min { abs(steps[$0] - value) < abs(steps[$1] - value) }!
}

private func nearest(logOf value: Double, in steps: [Double]) -> Int {
    steps.indices.min { abs(log(steps[$0] / value)) < abs(log(steps[$1] / value)) }!
}

@Test func aGrooveBarHasAKickOnEveryBeatAndClapsOnTwoAndFour() {
    var run = TechnoRun(["groove"])
    run.run(bars: 16)
    let notes = run.notes
    var clapBars = 0
    for bar in 0..<16 {
        let kicks = steps(notes, layer: "kick", bar: bar)
        #expect(Set([0, 4, 8, 12]).isSubset(of: kicks), "bar \(bar): \(kicks)")
        let claps = steps(notes, layer: "clap", bar: bar)
        if !claps.isEmpty {
            clapBars += 1
            #expect(Set([4, 12]).isSubset(of: claps), "bar \(bar): \(claps)")
        }
    }
    #expect(clapBars >= 1)
    // Velocity × 0.9 to 1.1 on each hit (345): the beat kicks are 1.
    let beatKicks = notes.filter { $0.layer == "kick" && step(of: $0) % 4 == 0 }
    #expect(beatKicks.allSatisfy { (0.9...1.1).contains($0.velocity) })
}

@Test func hatsOpenOnTheOffbeatEighths() {
    var run = TechnoRun(["groove", "lift", "peak"])
    run.run(bars: 48)
    let hats = run.notes.filter { $0.layer == "hats" }
    // The run stops just after bar 48 starts.
    let bars = Set(hats.map(barIndex(of:))).subtracting([48])
    #expect(bars.count >= 16)
    for bar in bars {
        let inBar = hats.filter { barIndex(of: $0) == bar }
        let open = inBar.filter { $0.voice.hasPrefix("hat-open-b") }.map { step(of: $0) % 16 }.sorted()
        #expect(open == [2, 6, 10, 14], "bar \(bar): \(open)")
        #expect(inBar.filter { !$0.voice.hasPrefix("hat-open-b") }.allSatisfy { step(of: $0) % 4 != 2 })
    }
    #expect(
        Set(hats.map(\.voice)).isSubset(of: ["hat-1", "hat-2", "hat-3", "hat-4"] + (0...3).map { "hat-open-b\($0)" }))
}

@Test func bassNeverPlaysOnABeatAndFollowsTheChordRoot() {
    var run = TechnoRun(["groove", "lift", "peak"])
    run.run(bars: 48)
    let bass = run.notes.filter { $0.layer == "bass" }
    #expect(bass.count > 100)
    for note in bass {
        #expect(step(of: note) % 4 != 0, "\(note)")
        let root = roots[run.chords[barIndex(of: note)]!]
        #expect([0, 7, 10, 12].contains(note.midi! - root), "\(note) root \(root)")
        #expect(note.voice.hasPrefix("bass-b"))
    }
}

@Test func acidPlaysTwoOctavesAboveTheRootAndSlidesLastLonger() {
    var run = TechnoRun(["peak"])
    run.amounts = ["acid": 1]
    run.run(bars: 32)
    let acid = run.notes.filter { $0.layer == "acid" }
    #expect(acid.count > 100)
    let plain = 0.7 * 0.7 * stepSeconds + 0.02
    let slide = 0.7 * 1.9 * stepSeconds + 0.02
    var lengths: Set<Double> = []
    for note in acid {
        let root = roots[run.chords[barIndex(of: note)]!]
        #expect([0, 3, 7, 10, 12, 15].contains(note.midi! - root - 24), "\(note) root \(root)")
        // A step-0 note that would start early starts on its bar line, up to 2 ms later, and keeps its release.
        let length = note.release! - note.time
        let isPlain = abs(length - plain) <= 0.002
        #expect(isPlain || abs(length - slide) <= 0.002, "\(note)")
        lengths.insert(isPlain ? plain : slide)
    }
    #expect(lengths == [plain, slide])
}

@Test func everyBarWithChordsHasAStab() {
    var run = TechnoRun(["lift", "peak", "breakdown", "peak"], seed: 2)
    run.run(bars: 56)
    let stabs = run.notes.filter { $0.layer == "stab" }
    let bars = Set(stabs.map(barIndex(of:)))
    #expect(bars.count >= 16)
    // A Section whose chords play has a stab in every bar (205, 209).
    for (first, length) in [(0, 16), (16, 16), (32, 8), (40, 16)] {
        let section = Set(first..<first + length)
        guard !bars.isDisjoint(with: section) else { continue }
        #expect(section.isSubset(of: bars), "section from bar \(first)")
    }
}

@Test func introPlaysOnlyKickHatsAndPercAndTheBreakdownHasNoKick() {
    var run = TechnoRun(["intro", "breakdown"])
    run.run(bars: 24)
    let notes = run.notes
    // The intro's last bar has a clap fill (382), so it is left out.
    let intro = Set(notes.filter { barIndex(of: $0) < 15 }.map(\.layer))
    #expect(intro.isSubset(of: ["kick", "hats", "perc"]), "\(intro)")
    #expect(intro.contains("kick"))
    let breakdown = notes.filter { (16..<24).contains(barIndex(of: $0)) }
    #expect(!breakdown.isEmpty)
    #expect(!breakdown.contains { $0.layer == "kick" })
}

@Test func aSectionStartMakesNewPatternsAndMutationChangesAtMostThreeStepsEveryFourBars() {
    var run = TechnoRun(["groove", "lift"])
    run.run(bars: 32)
    let changed = { (layer: TechnoLayer, bar: Int) -> Int in
        zip(run.patterns[bar]![layer]!, run.patterns[bar - 1]![layer]!).filter { $0 != $1 }.count
    }
    #expect(run.patterns[16]! != run.patterns[15]!)
    for layer in [TechnoLayer.hats, .bass, .perc, .stab, .acid] {
        #expect(changed(layer, 16) > 0, "\(layer)")
    }
    var mutated = 0
    for bar in 1..<32 where bar != 16 {
        for layer in TechnoLayer.allCases {
            if bar % 4 == 0 {
                #expect(changed(layer, bar) <= 3, "bar \(bar) \(layer)")
                mutated += changed(layer, bar)
            } else {
                #expect(changed(layer, bar) == 0, "bar \(bar) \(layer)")
            }
        }
    }
    #expect(mutated > 0)
}

@Test func theChordMovesEveryEightBarsAndAtEachSectionStart() {
    var run = TechnoRun(["lift", "peak"], seed: 3)
    run.run(bars: 32)
    // The first Section start moves the chord from 0 to 1 (370); then every 8 bars (380) and the next start.
    for bar in 0..<32 {
        #expect(run.chords[bar] == (1 + bar / 8) % 4, "bar \(bar)")
    }
    let stabs = run.notes.filter { $0.layer == "stab" }
    #expect(stabs.count > 32)
    for note in stabs {
        let chord = (1 + barIndex(of: note) / 8) % 4
        #expect(note.voice.hasPrefix("stab-\(chordNames[chord])-b"), "\(note)")
    }
}

@Test func theLastBarOfASectionHasAClapFill() {
    var run = TechnoRun(["groove", "lift"])
    run.run(bars: 17)
    let fill = run.notes.filter { $0.layer == "clap" && barIndex(of: $0) == 15 && step(of: $0) % 16 >= 12 }
        .sorted { $0.time < $1.time }
    #expect(fill.map { step(of: $0) % 16 } == [12, 13, 14, 15])
    #expect(zip(fill, fill.dropFirst()).allSatisfy { $0.velocity < $1.velocity })
    #expect(steps(run.notes, layer: "kick", bar: 15).allSatisfy { $0 <= 12 })
    #expect(steps(run.notes, layer: "kick", bar: 15).contains(12))
}

@Test func theBreakdownBuildsAClapRollAndARiserThatEndsOnTheDrop() throws {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.run(bars: 26)
    let notes = run.notes
    for bar in 16..<22 { #expect(steps(notes, layer: "clap", bar: bar).isEmpty, "bar \(bar)") }
    #expect(steps(notes, layer: "clap", bar: 22) == Array(stride(from: 0, to: 16, by: 2)))
    #expect(steps(notes, layer: "clap", bar: 23) == Array(0..<16))
    let roll = notes.filter { $0.layer == "clap" && (22..<24).contains(barIndex(of: $0)) }
    #expect(roll.allSatisfy { (0.25 * 0.9...0.9 * 1.1).contains($0.velocity) })
    let risers = notes.filter { $0.voice.hasPrefix("riser-") }
    let riser = try #require(risers.first)
    #expect(risers.count == 1)
    #expect(riser.layer == "build" && riser.voice == "riser-126")
    #expect(abs(riser.time - run.lines[22]!) < 1e-9)
    #expect(abs(riser.release! - run.lines[24]!) <= 0.001)
}

/// A Tempo set right after a window that ends exactly on a bar line takes effect on that line. The bar must not have
/// been composed at the old tempo.
@Test func aTempoSetWhenTheWindowEndsOnABarLinePlacesThatBarAtTheNewTempo() {
    var run = TechnoRun(["groove"])
    // The run stops well before the line, so that the window of the next tick starts before it.
    run.run(toStep: 20 * 16 + 2)
    run.tick(endingOnLineOf: 21)
    run.bpm = 142
    run.run(bars: 23)
    let line = run.lines[21]!
    let clock142 = MusicClock(bpm: 142, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.12, startTime: line)
    #expect(abs(run.lines[22]! - clock142.time(ofStep: 16)) < 1e-9)
    let notes = run.notes.filter { $0.time >= line && $0.time < run.lines[23]! }
    #expect(notes.count > 20)
    for note in notes {
        let step = Int(((note.time - line) / clock142.stepSeconds).rounded())
        let limit = note.layer == "kick" ? 1e-9 : 0.002 + 1e-9
        #expect(abs(note.time - clock142.time(ofStep: step)) <= limit, "\(note)")
    }
    // Bar 21 keeps its four beats inside the bar, at 142 BPM.
    let kicks = notes.filter { $0.layer == "kick" && $0.time < run.lines[22]! }.map(\.time)
    for beat in [0, 4, 8, 12] {
        #expect(kicks.contains { abs($0 - clock142.time(ofStep: beat)) < 1e-9 }, "beat \(beat)")
    }
}

/// The same on the build's first bar line: the riser is sent from the new tempo.
@Test func aTempoSetWhenTheWindowEndsOnTheBuildsLineKeepsTheRiserNearTheDrop() throws {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.run(toStep: 21 * 16 + 3)
    run.tick(endingOnLineOf: 22)
    run.bpm = 142
    run.run(bars: 26)
    let riser = try #require(run.notes.first { $0.voice.hasPrefix("riser-") })
    #expect(riser.voice == "riser-142")
    #expect(abs(riser.release! - run.lines[24]!) <= 0.001)
}

/// The app can be suspended and come back with the clock past a bar line. A clock jump into the build's first bar
/// still sends the riser, from the window's start, and it ends on the drop. A jump into a rising Section's first bar
/// still sends the crash.
@Test func aClockJumpIntoTheBuildsFirstBarStillSendsTheRiser() throws {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.run(toStep: 20 * 16)
    run.jump(toStep: 22 * 16 + 2)
    run.run(bars: 26)
    let risers = run.notes.filter { $0.voice.hasPrefix("riser-") }
    let riser = try #require(risers.first)
    #expect(risers.count == 1)
    #expect(riser.voice == "riser-126" && riser.layer == "build")
    #expect(abs(riser.time - run.clock126.time(ofStep: 22 * 16 + 2)) < 1e-9)
    #expect(abs(riser.release! - run.lines[24]!) <= 0.001)
}

@Test func aClockJumpIntoARisingSectionsFirstBarStillSendsTheCrash() throws {
    var run = TechnoRun(["peak", "breakdown", "peak"])
    run.run(toStep: 22 * 16)
    run.jump(toStep: 24 * 16 + 2)
    run.run(bars: 26)
    let crash = try #require(run.notes.first { $0.voice == "crash" })
    #expect(abs(crash.time - run.clock126.time(ofStep: 24 * 16 + 2)) < 1e-9)
}

/// A riser already sent keeps its release when Remix ends the build's Section early.
@Test func aRiserAlreadySentKeepsItsReleaseWhenRemixShortensTheSection() throws {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.run(toStep: 22 * 16 + 2)
    run.remix()
    run.run(bars: 26)
    let risers = run.notes.filter { $0.voice.hasPrefix("riser-") }
    let riser = try #require(risers.first)
    #expect(risers.count == 1)
    #expect(abs(riser.release! - 24 * 16 * stepSeconds) <= 0.001)
    // The peak starts on the line of bar 23 with a crash, so the Section did end early.
    let crash = try #require(run.notes.first { $0.voice == "crash" })
    #expect(abs(crash.time - run.lines[23]!) < 1e-9)
}

/// Review Focus 4: the riser is sent when the window reaches the build, from the tempo the clock has then.
@Test func aTempoChangeBeforeTheBuildKeepsTheRiserOnTheDrop() throws {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.run(toStep: 20 * 16 + 2)
    run.bpm = 142
    run.run(bars: 26)
    let riser = try #require(run.notes.first { $0.voice.hasPrefix("riser-") })
    #expect(riser.voice == "riser-142")
    #expect(abs(riser.release! - run.lines[24]!) <= 0.001)
}

/// How much shorter a bar at 142 BPM is than one at 126 BPM.
private let oneBarFrom126To142 = 16 * 60 / 4 * (1 / 126.0 - 1 / 142.0)

/// Review Focus 4 inside the build: a Tempo set at step 2 of its last bar (step 370) or of its first bar (step 354).
/// The first takes effect on the drop's line, so the riser still ends on it. The second takes effect on the line of
/// the build's last bar, after the riser was sent from the old tempo: the riser then ends within one bar's tempo
/// difference of the drop.
@Test(arguments: [(370, 0.001), (354, oneBarFrom126To142 + 0.001)] as [(Int, Double)])
func aTempoChangeInsideTheBuildKeepsTheRiserNearTheDrop(at step: Int, within tolerance: Double) throws {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.run(toStep: step)
    run.bpm = 142
    run.run(bars: 26)
    let riser = try #require(run.notes.first { $0.voice.hasPrefix("riser-") })
    #expect(riser.voice == "riser-126")
    #expect(abs(riser.release! - run.lines[24]!) <= tolerance)
}

@Test func aRisingSectionStartsWithACrashButTheFirstSectionDoesNot() {
    var run = TechnoRun(["peak", "breakdown", "peak"])
    run.run(bars: 26)
    let crashes = run.notes.filter { $0.voice == "crash" }
    #expect(crashes.count == 1)
    #expect(crashes.allSatisfy { $0.layer == "build" && $0.release == nil })
    #expect(crashes.allSatisfy { abs($0.time - run.lines[24]!) < 1e-9 })
}

@Test func focusStartsNoCrashAndNoBuild() {
    var run = TechnoRun(["groove", "breakdown", "peak"])
    run.purpose = .focus
    run.run(bars: 26)
    #expect(!run.notes.contains { $0.layer == "build" })
    #expect(steps(run.notes, layer: "clap", bar: 23).count < 16)
}

/// The switch from Relax to Focus in the build: the riser already sent ends with its note, and nothing of the build
/// starts from the next bar line on.
@Test func aSwitchToFocusInTheBuildKeepsTheRiserAndStartsNoMore() throws {
    var run = TechnoRun(["groove", "breakdown", "peak", "breakdown", "peak"])
    run.run(toStep: 22 * 16 + 2)
    run.purpose = .focus
    run.run(bars: 52)
    let build = run.notes.filter { $0.layer == "build" }
    let riser = try #require(build.first)
    #expect(build.count == 1)
    #expect(riser.voice == "riser-126")
    #expect(abs(riser.release! - run.lines[24]!) <= 0.001)
    #expect(steps(run.notes, layer: "clap", bar: 23).count < 16)
}

@Test(arguments: [0.2, 0.95])
func brightnessFollowsEnergyAndTheSlowSine(energy: Double) {
    var run = TechnoRun(["peak"], energy: energy)
    run.amounts = ["hats": 1, "bass": 1, "stab": 1, "acid": 1]
    run.run(bars: 32)
    var voices: [String: Set<String>] = [:]
    for note in run.notes where ["bass", "acid", "stab"].contains(note.layer) || note.voice.hasPrefix("hat-open") {
        let bar = barIndex(of: note)
        let phase = Double(bar) + Double(step(of: note) % 16) / 16
        let level = run.energies[bar]!
        let expected: String
        switch note.layer {
        case "bass":
            let cutoff = (140 + 420 * level) * (0.6 + 0.8 * (0.5 + 0.5 * sin(phase / 32 * 2 * .pi)))  // 276
            expected = "bass-b\(nearest(logOf: cutoff, in: [160, 270, 450, 750]))"
        case "acid":
            let cutoff = 300 + 2600 * level * (0.5 + 0.5 * sin(phase / 12 * 2 * .pi))  // 310
            expected = "acid-b\(nearest(logOf: cutoff, in: [400, 800, 1500, 2800]))"
        case "stab":
            expected = "stab-\(chordNames[run.chords[bar]!])-b\(nearest(level, in: [0.2, 0.45, 0.7, 0.95]))"
        default:
            expected = "hat-open-b\(nearest(level, in: [0.2, 0.45, 0.7, 0.95]))"
        }
        #expect(note.voice == expected, "\(note)")
        voices[note.layer, default: []].insert(note.voice)
    }
    #expect(Set(voices.keys) == ["bass", "acid", "stab", "hats"])
    // The slow sine moves the bass and the acid through more than one step.
    #expect(voices["bass"]!.count > 1 && voices["acid"]!.count > 1)
}

@Test func theKickIsOnItsStepAndOtherNotesWithinTwoMilliseconds() {
    var run = TechnoRun(["groove", "peak", "breakdown", "peak"])
    run.run(bars: 56)
    let clock = MusicClock(bpm: 126, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.12, startTime: 0)
    let notes = run.notes
    #expect(notes.count > 1000)
    for note in notes {
        let offset = note.time - clock.time(ofStep: step(of: note))
        let limit = ["kick", "build"].contains(note.layer) ? 1e-9 : 0.002 + 1e-9
        #expect(abs(offset) <= limit, "\(note)")
    }
}

/// Review Focus 5: an Amount moved in the middle of a bar changes the layer's pattern on the next bar line.
@Test func aNewAmountChangesThePatternOnTheNextBarLine() {
    var reference = TechnoRun(["groove"])
    reference.run(bars: 8)
    var run = TechnoRun(["groove"])
    run.run(toStep: 4 * 16 + 5)
    run.amounts = ["hats": 1]
    run.run(bars: 8)
    // Steps 6 to 15 of the bar keep their notes.
    let barFour = { (notes: [Note]) in notes.filter { barIndex(of: $0) <= 4 } }
    #expect(barFour(run.notes) == barFour(reference.notes))
    #expect(run.patterns[5]![.hats]! != run.patterns[4]![.hats]!)
    #expect(reference.patterns[5]![.hats]! == reference.patterns[4]![.hats]!)
    // No step is composed twice: each layer plays at most one note on a step.
    let counts = Dictionary(grouping: run.notes, by: { "\($0.layer) \(step(of: $0))" }).mapValues(\.count)
    #expect(counts.values.allSatisfy { $0 == 1 })
}

@Test func notesStayInsideTheWindowInTimeOrderAtAnyTickSize() {
    let run = { (tick: Double) -> TechnoRun in
        var run = TechnoRun(["groove", "lift", "peak", "breakdown", "peak"], seed: 5)
        run.run(bars: 74, tick: tick)
        return run
    }
    let fine = run(0.02)
    let coarse = run(0.1)
    for run in [fine, coarse] {
        for (window, output) in run.outputs {
            #expect(output.notes.allSatisfy { window.contains($0.time) })
            #expect(zip(output.notes, output.notes.dropFirst()).allSatisfy { $0.time <= $1.time })
        }
    }
    // The last bar may be cut off at a different place.
    let end = fine.lines[73]!
    let order = { (notes: [Note]) in
        notes.filter { $0.time < end }.sorted { ($0.time, $0.layer) < ($1.time, $1.layer) }
    }
    let fineNotes = order(fine.notes)
    #expect(fineNotes.count > 2000, "\(fineNotes.count)")
    #expect(fineNotes == order(coarse.notes))
    #expect(fineNotes.contains { $0.voice == "crash" } && fineNotes.contains { $0.voice.hasPrefix("riser-") })
}

@Test func remixChangesThePatternsButNotTheChords() {
    var run = TechnoRun(["groove"], seed: 7)
    run.run(bars: 4)
    let chord = run.composer.chordIndex
    let patterns = run.composer.patterns
    run.composer.remix(using: &run.generator)
    #expect(run.composer.chordIndex == chord)
    #expect(run.composer.patterns != patterns)
}

@Test func theTechnoComposerIsRegisteredAndLeavesTheSectionsAndTheBusToneAlone() {
    #expect(Composers.make(id: "techno") is TechnoComposer)
    #expect(TechnoComposer().nextSection(after: "groove", candidates: ["lift"], purpose: .relax, settle: 0) == nil)
    var run = TechnoRun(["groove"])
    run.run(bars: 2)
    #expect(run.outputs.allSatisfy { $0.output.busTone == nil })
}
