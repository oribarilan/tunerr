import Testing

@testable import Conductor

/// The Lounge Sections with the prototype's bars and energies (`prototypes/music/lounge.html:209-216`).
private let sections: [String: Section] = Dictionary(
    uniqueKeysWithValues: [
        ("intro", 4, 0.25), ("verse", 12, 0.5), ("bridge", 8, 0.6), ("solo", 12, 0.78), ("calm", 8, 0.2),
        ("hush", 8, 0.06),
    ].map { id, bars, energy in
        (id, Section(id: id, label: id, dialTargets: [:], next: [], bars: bars, energy: energy))
    })

/// The chord tones of each quality above the root (lounge.html:163-166).
private let tones: [String: [Int]] = [
    "maj9": [4, 7, 11, 14], "6/9": [4, 7, 9, 14], "m9": [3, 7, 10, 14], "m6": [3, 7, 9, 14], "9": [4, 7, 10, 14],
    "13": [4, 9, 10, 14], "7b9": [4, 7, 10, 13], "7#11": [4, 6, 10, 14],
]

/// Every chord of the progressions as (semitones above the key, quality), with the tritone substitute of V
/// (lounge.html:170-178, 320).
private let chords: [(degree: Int, quality: String)] = [
    (0, "maj9"), (2, "m9"), (7, "13"), (9, "m9"), (7, "7b9"), (2, "9"), (1, "7#11"), (5, "maj9"), (10, "9"),
    (4, "m9"), (9, "7b9"), (5, "m9"), (10, "13"), (3, "maj9"), (8, "13"), (5, "m6"), (0, "6/9"),
]

private func pitchClasses(_ chord: (degree: Int, quality: String), key: Int) -> Set<Int> {
    Set(tones[chord.quality]!.map { (key + chord.degree + $0) % 12 })
}

/// A run at 124 BPM, 2 steps per beat and 8 beats per bar, with the prototype's swing of 6 % (lounge.html:121).
private func loungeRun(_ plan: [String], seed: UInt64 = 1, bpm: Double = 124) -> ComposerRun<LoungeComposer> {
    ComposerRun(
        LoungeComposer(), clock: MusicClock(bpm: bpm, stepsPerBeat: 2, beatsPerBar: 8, swing: 0.06, startTime: 0),
        plan: plan.map { sections[$0]! }, energy: \.energy, seed: seed)
}

private let stepSeconds = 60 / 124.0 / 2

/// The step a note belongs to, counted from the start at 124 BPM. A note starts from 4 ms before its step to about
/// 45 ms after it (swing, timing, strum).
private func step(of note: Note) -> Int { Int(((note.time + 0.005) / stepSeconds).rounded(.down)) }

/// What each half bar (8 steps) plays, by its number from the start.
private struct Half {
    /// The pitch classes of the guitar's chord strokes on all steps but the last of the half, which may anticipate.
    var strokes: Set<Int> = []
    var bass: Int?
    /// The vibes notes on even steps.
    var strongVibes: [Int] = []
}

private func halves(_ notes: [Note]) -> [Int: Half] {
    var halves: [Int: Half] = [:]
    // A chord stroke plays the four notes of the voicing; the thumb plays below them (lounge.html:440-444).
    for (step, notes) in Dictionary(grouping: notes.filter { $0.voice == "guitar" }, by: step(of:))
    where notes.count >= 4 && step % 8 != 7 {
        halves[step / 8, default: Half()].strokes.formUnion(notes.compactMap(\.midi).sorted().suffix(4).map { $0 % 12 })
    }
    for note in notes where note.voice == "bass" && step(of: note) % 8 == 0 {
        halves[step(of: note) / 8, default: Half()].bass = note.midi
    }
    for note in notes where note.voice == "vibes" && step(of: note) % 2 == 0 {
        halves[step(of: note) / 8, default: Half()].strongVibes.append(note.midi!)
    }
    return halves
}

struct LoungeComposerTests {
    @Test func theRimPlaysTheBossaClaveEveryCycle() {
        var run = loungeRun(["verse"])
        run.purpose = .focus
        run.run(bars: 12)
        let rim = run.notes.filter { $0.voice == "rim" }
        for bar in 0..<12 {
            for step in [0, 3, 6, 10, 13] {
                let time = run.clock.time(ofStep: bar * 16 + step)
                #expect(rim.contains { abs($0.time - time) <= 0.005 }, "bar \(bar) step \(step)")
            }
        }
    }

    @Test func theBrushesSweepOnEveryBeatAndKickOnEachBarsFirstBeat() {
        var run = loungeRun(["verse"])
        run.purpose = .focus
        run.run(bars: 12)
        // The run writes the start of bar 12 too.
        let sweeps = run.notes.filter { $0.voice.hasPrefix("sweep-") && step(of: $0) < 12 * 16 }
        let kicks = run.notes.filter { $0.voice == "kick" }
        #expect(sweeps.count == 12 * 8)
        for bar in 0..<12 {
            for step in stride(from: 0, to: 16, by: 2) {
                let time = run.clock.time(ofStep: bar * 16 + step)
                #expect(sweeps.contains { abs($0.time - time) <= 0.001 }, "bar \(bar) step \(step)")
            }
            for step in [0, 8] {
                let time = run.clock.time(ofStep: bar * 16 + step)
                #expect(kicks.contains { abs($0.time - time) <= 0.005 }, "bar \(bar) step \(step)")
            }
        }
    }

    @Test(arguments: [(110.0, "110"), (124, "124"), (140, "140")])
    func theSweepTakeFollowsTheTempo(bpm: Double, take: String) {
        var run = loungeRun(["verse"], bpm: bpm)
        run.run(bars: 4)
        let voices = Set(run.notes.map(\.voice).filter { $0.hasPrefix("sweep-") })
        #expect(voices == ["sweep-\(take)a", "sweep-\(take)b"])
    }

    @Test func eachHalfCycleHasOneChord() throws {
        var run = loungeRun(["intro", "verse", "bridge", "solo", "calm", "hush"])
        run.run(bars: 52)
        let key = try #require(run.composer.key)
        let strokes = halves(run.notes).filter { !$0.value.strokes.isEmpty }
        #expect(strokes.count > 80, "\(strokes.count)")
        for (half, played) in strokes {
            #expect(chords.contains { played.strokes.isSubset(of: pitchClasses($0, key: key)) }, "half \(half)")
        }
    }

    @Test func theBassPlaysTheRootOnEachBarsFirstStep() throws {
        // Hush has no bass.
        var run = loungeRun(["intro", "verse", "bridge", "solo", "calm"])
        run.run(bars: 44)
        let key = try #require(run.composer.key)
        let halves = halves(run.notes)
        for half in 0..<88 {
            let played = try #require(halves[half]?.bass, "half \(half)")
            #expect((36...47).contains(played), "half \(half)")
            // The root of the chord that the guitar plays in the half.
            let strokes = halves[half]!.strokes
            #expect(
                chords.contains {
                    ($0.degree + key) % 12 == played % 12 && strokes.isSubset(of: pitchClasses($0, key: key))
                },
                "half \(half): bass \(played), strokes \(strokes)")
        }
    }

    @Test func vibesNotesOnStrongEighthsAreChordTones() throws {
        var run = loungeRun(["verse", "bridge", "solo"])
        run.amounts = ["vibes": 1]
        run.run(bars: 32)
        let key = try #require(run.composer.key)
        let halves = halves(run.notes).filter { !$0.value.strongVibes.isEmpty }
        #expect(halves.count > 20, "\(halves.count)")
        for (half, played) in halves {
            let bass = try #require(played.bass)
            #expect(played.strongVibes.allSatisfy { (65...86).contains($0) })
            let vibes = Set(played.strongVibes.map { $0 % 12 })
            #expect(
                chords.contains { chord in
                    let tones = pitchClasses(chord, key: key).union([(key + chord.degree) % 12])
                    return (key + chord.degree) % 12 == bass % 12 && played.strokes.isSubset(of: tones)
                        && vibes.isSubset(of: tones)
                }, "half \(half): vibes \(vibes)")
        }
    }

    /// A ringing note fades one release time constant after the prototype's note-off, minus the renderer's 30 ms fade:
    /// guitar `dur + 0.06` (lounge.html:436), bass `dur + 0.06` (453), vibes `dur + 0.3 + 0.15` (467).
    @Test(arguments: [1, 2, 3] as [UInt64])
    func aRingingNoteReleasesOneTimeConstantAfterItsNoteOff(seed: UInt64) {
        // Focus, so that no part sits out.
        var run = loungeRun(["verse"], seed: seed)
        run.purpose = .focus
        run.amounts = ["vibes": 1]
        run.run(bars: 12)
        // A note timed before 0 starts at the first window's start instead, which moves it by up to 4 ms from its
        // release.
        let ringing = run.notes.filter { $0.time > 0 }
        let steps = { (seconds: Double) in Int((seconds / stepSeconds).rounded()) }
        // A bass note holds 0.92 of the steps to its next hit in the bar, at most 5 (lounge.html:498).
        let bass = Dictionary(grouping: ringing.filter { $0.voice == "bass" }, by: { step(of: $0) / 16 })
            .filter { $0.key < 12 }
        #expect(bass.count == 12)
        for notes in bass.values {
            let notes = notes.sorted { $0.time < $1.time }
            for (index, note) in notes.enumerated() {
                let next = index + 1 < notes.count ? steps(notes[index + 1].time - note.time) : 16 - step(of: note) % 16
                let held = Double(min(5, next)) * stepSeconds * 0.92
                #expect(abs(note.release! - note.time - (held + 0.06 - 0.03)) <= 0.001, "\(note)")
            }
        }
        // A guitar note holds 0.9 of up to 6 steps; the thumb holds at least 0.5 s (lounge.html:441, 490-491).
        let guitar = ringing.filter { $0.voice == "guitar" }
        #expect(guitar.count > 100)
        for note in guitar {
            let held = note.release! - note.time - (0.06 - 0.03)
            let holds = [0.5] + (1...6).map { Double($0) * stepSeconds * 0.9 }
            #expect(holds.contains { abs(held - $0) <= 0.001 }, "\(note)")
        }
        // A vibes note holds its length in whole steps (lounge.html:499).
        let vibes = ringing.filter { $0.voice == "vibes" }
        #expect(vibes.count > 20)
        for note in vibes {
            let held = note.release! - note.time - (0.3 + 0.15 - 0.03)
            #expect((1...16).contains { abs(held - Double($0) * stepSeconds) <= 0.001 }, "\(note)")
        }
        #expect(run.notes.filter { ["kick", "tap", "rim"].contains($0.voice) }.allSatisfy { $0.release == nil })
    }

    @Test func fillsPlayOnlyInRelax() {
        // The roll on the verse's last bar before the bridge: taps from step 12 on, and a kick on step 12
        // (lounge.html:481, 573). No pattern has a tap or a kick on step 12 (lounge.html:241-244).
        let drums = { (purpose: Purpose) -> [Note] in
            var run = loungeRun(["verse", "bridge"])
            run.purpose = purpose
            run.run(bars: 13)
            return run.notes.filter { ["kick", "tap"].contains($0.voice) && step(of: $0) % 16 >= 12 }
        }
        let relax = drums(.relax)
        for offset in 12..<16 {
            #expect(relax.contains { $0.voice == "tap" && step(of: $0) == 11 * 16 + offset }, "step \(offset)")
        }
        #expect(relax.contains { $0.voice == "kick" && step(of: $0) == 11 * 16 + 12 })
        #expect(!drums(.focus).contains { step(of: $0) % 16 == 12 })
    }

    @Test func theBrushesCountTheBandInFromASectionWithoutThem() {
        // Calm has no brushes and the verse has them: in Relax, the brushes tap steps 12 and 14 of calm's last bar
        // and play nothing else in calm (lounge.html:484, 572).
        var run = loungeRun(["calm", "verse"])
        run.run(bars: 9)
        let calm = run.notes.filter { $0.layer == "brushes" && step(of: $0) < 8 * 16 }
        #expect(calm.allSatisfy { $0.voice == "tap" })
        #expect(calm.map(step(of:)).sorted() == [7 * 16 + 12, 7 * 16 + 14])
    }

    @Test func focusKeepsEnergyBetween044And056() {
        var run = loungeRun(["verse", "bridge", "verse"])
        run.purpose = .focus
        run.run(bars: 32)
        #expect(run.energies.allSatisfy { (0.44...0.56).contains($0) })
    }

    @Test func energyNeverRisesInSleep() {
        // The verse's Sleep target starts at 0.5, above the starting energy of 0.25.
        var run = loungeRun(["verse", "calm", "hush"])
        run.purpose = .sleep
        run.settlePerSecond = 1.0 / 120
        run.run(bars: 28)
        #expect(run.energies.count > 90)
        #expect(zip(run.energies, run.energies.dropFirst()).allSatisfy { $1 <= $0 })
    }

    @Test func sleepWalksVerseCalmHushAndStaysInHush() {
        let composer = LoungeComposer()
        let path = [0.2, 0.5, 0.9, 1.0].map {
            composer.nextSection(after: "verse", candidates: ["verse", "calm", "hush"], purpose: .sleep, settle: $0)
        }
        #expect(path == ["verse", "calm", "hush", "hush"])
        // Sleep never walks back up the path (lounge.html:506).
        #expect(composer.nextSection(after: "hush", candidates: ["intro"], purpose: .sleep, settle: 0.2) == "hush")
        for purpose in [Purpose.relax, .focus] {
            #expect(composer.nextSection(after: "verse", candidates: ["bridge"], purpose: purpose, settle: 0.5) == nil)
        }
    }

    @Test func theDrumsStopInSleepAfterHalfTheSettle() {
        var run = loungeRun(["verse"])
        run.purpose = .sleep
        run.settle = 0.6
        run.run(bars: 8)
        #expect(!run.notes.contains { ["brushes", "rim"].contains($0.layer) })
        #expect(run.notes.contains { $0.layer == "guitar" })
    }

    @Test func notesStayInsideTheWindowAndInTimeOrder() {
        var run = loungeRun(["verse", "bridge"])
        run.run(bars: 4, tick: 0.37)
        run.time += 7.3
        run.run(bars: 14, tick: 0.29)
        #expect(run.notes.count > 300, "\(run.notes.count)")
        for (window, output) in run.outputs {
            #expect(output.notes.allSatisfy { window.contains($0.time) })
            #expect(zip(output.notes, output.notes.dropFirst()).allSatisfy { $0.time <= $1.time })
        }
    }

    @Test func twoTickSizesWriteTheSameNotes() {
        let notes = { (tick: Double) -> [Note] in
            var run = loungeRun(["verse", "bridge"], seed: 3)
            run.run(bars: 24, tick: tick)
            // The last bar may be cut off at a different place.
            return run.notes.filter { $0.time < 23 * 16 * stepSeconds }.sorted {
                (step(of: $0), $0.voice, $0.midi ?? -1, $0.time) < (step(of: $1), $1.voice, $1.midi ?? -1, $1.time)
            }
        }
        let fine = notes(0.1)
        let coarse = notes(0.37)
        #expect(fine.count > 500, "\(fine.count)")
        #expect(fine.count == coarse.count)
        for (a, b) in zip(fine, coarse) {
            #expect(a.voice == b.voice && a.midi == b.midi && a.velocity == b.velocity, "\(a) \(b)")
            #expect(abs(a.time - b.time) <= 0.005, "\(a) \(b)")
        }
    }

    @Test func remixChangesThePatternsButNotTheKey() throws {
        var run = loungeRun(["verse"], seed: 7)
        run.run(bars: 2)
        let key = try #require(run.composer.key)
        let patterns = run.composer.patterns
        run.composer.remix(using: &run.generator)
        #expect(run.composer.key == key)
        #expect(run.composer.patterns != patterns)
    }

    @Test func aLayerWhoseAmountChangesGetsANewPattern() {
        var run = loungeRun(["verse"])
        run.run(bars: 2)
        let before = run.composer.patterns
        run.amounts["brushes"] = 1
        // One more window inside the bar: no new bar, so no pattern changes for another reason.
        run.tick()
        let after = run.composer.patterns
        #expect(after[.brushes] != before[.brushes])
        for layer in LoungeLayer.allCases where layer != .brushes {
            #expect(after[layer] == before[layer], "\(layer)")
        }
    }

    @Test func theLoungeComposerIsRegistered() {
        #expect(Composers.make(id: "lounge") is LoungeComposer)
    }
}
