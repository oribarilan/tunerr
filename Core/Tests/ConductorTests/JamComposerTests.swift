import Testing

@testable import Conductor

/// The Jam Sections with the prototype's bars and energies (`prototypes/music/jam.html:215-222`).
private let sections: [String: Section] = Dictionary(
    uniqueKeysWithValues: [
        ("groove", 16, 0.5), ("solo", 16, 0.52), ("trade", 16, 0.62), ("breakdown", 8, 0.32), ("hits", 4, 0.82),
        ("simmer", 16, 0.28),
    ].map { id, bars, energy in
        (id, Section(id: id, label: id, dialTargets: [:], next: [], bars: bars, energy: energy))
    })

/// A run at 100 BPM, 4 steps per beat and 4 beats per bar, with the prototype's swing of 22 % (jam.html:120). A step
/// is 0.15 s and an odd step comes 22 ms late. `JamLeadTests` shares it and the helpers below.
func jamRun(_ plan: [String], seed: UInt64 = 1) -> ComposerRun<JamComposer> {
    ComposerRun(
        JamComposer(), clock: MusicClock(bpm: 100, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.22, startTime: 0),
        plan: plan.map { sections[$0]! }, energy: \.energy, seed: seed)
}

private let stepSeconds = 0.15
let jamBarSeconds = 16 * stepSeconds

/// The time of a step at the run's steady tempo.
func jamTime(ofStep step: Int) -> Double {
    Double(step) * stepSeconds + (step % 2 == 1 ? 0.22 * stepSeconds * 0.66 : 0)
}

/// The step nearest the time.
func jamNearestStep(_ seconds: Double) -> Int {
    let guess = Int((seconds / stepSeconds).rounded(.down))
    return (max(guess - 1, 0)...guess + 1).min {
        abs(jamTime(ofStep: $0) - seconds) < abs(jamTime(ofStep: $1) - seconds)
    }!
}

/// The notes of one voice grouped by the step that they belong to. `lead` is how far the notes may start after the
/// step: the roll of the keys spreads a chord over up to 64 ms (five notes in simmer).
private func chords(_ notes: [Note], layer: String, lead: Double) -> [Int: [Note]] {
    Dictionary(grouping: notes.filter { $0.layer == layer }, by: { jamNearestStep($0.time - lead) })
}

private let allVoicings = JamComposer.vamps.flatMap(\.chords)

/// The energy of the bar: a window holds at most one bar line, and the energy moves at bar lines.
private func energy(ofBar bar: Int, in run: ComposerRun<JamComposer>) throws -> Double {
    let line = jamTime(ofStep: bar * 16)
    return run.energies[try #require(run.outputs.firstIndex { $0.window.upperBound > line })]
}

/// The vamp chord whose voicing the keys play on the first step of each bar, by bar.
private func keysChords(_ notes: [Note]) -> [Int: JamChord] {
    var found: [Int: JamChord] = [:]
    for (step, notes) in chords(notes, layer: "keys", lead: 0.036) where step % 16 == 0 {
        let played = Set(notes.compactMap(\.midi))
        found[step / 16] = allVoicings.first { Set($0.voicing).isSubset(of: played) }
    }
    return found
}

struct JamComposerTests {
    @Test func theGrooveHasAKickOnStepZeroAndTheBackbeatOnFiveAndThirteen() {
        var run = jamRun(["groove"])
        run.run(bars: 48)
        let drums = run.notes.filter { $0.layer == "drums" }
        let near = { (voices: [String], time: Double) in
            drums.filter { voices.contains($0.voice) && abs($0.time - time) <= 0.005 }
        }
        let backbeat = ["snare", "rim"]
        var fills = 0
        for bar in 0..<48 {
            let first = jamTime(ofStep: bar * 16)
            #expect(!near(["kick"], first).isEmpty, "bar \(bar)")
            // The backbeat sits 7 ms behind the step (jam.html:536).
            let five = near(backbeat, jamTime(ofStep: bar * 16 + 4) + 0.007)
            #expect(five.contains { $0.velocity >= 0.5 }, "bar \(bar) step 4")
            // The pattern always has a hat on step 12. A fill from step 8 or 12 stops the pattern and plays its own
            // hit on step 12 instead (jam.html:351-360, 526).
            let thirteen = jamTime(ofStep: bar * 16 + 12)
            if drums.contains(where: { $0.voice == "hat" && abs($0.time - thirteen) <= 0.01 }) {
                #expect(near(backbeat, thirteen + 0.007).contains { $0.velocity >= 0.5 }, "bar \(bar) step 12")
            } else {
                #expect(!near(["snare", "tom-0", "tom-1", "tom-2"], thirteen).isEmpty, "bar \(bar) step 12")
                fills += 1
            }
        }
        #expect(fills > 0)
    }

    @Test func theBackbeatIsACrossStickBelowEnergy032() throws {
        // The groove's energy is about 0.5; simmer's eases toward 0.28.
        var run = jamRun(["groove", "simmer"])
        run.run(bars: 32)
        var voices: Set<String> = []
        for bar in 0..<32 {
            let backbeat = run.notes.filter {
                ["snare", "rim"].contains($0.voice) && jamNearestStep($0.time) == bar * 16 + 4
            }
            let expected = try energy(ofBar: bar, in: run) < 0.32 ? "rim" : "snare"  // jam.html:536
            #expect(backbeat.map(\.voice) == [expected], "bar \(bar)")
            voices.insert(expected)
        }
        #expect(voices == ["rim", "snare"])
    }

    /// Review Focus 2: an open hat ends at the nominal time of the next hat that plays in its bar, or on step 0 of
    /// the next bar; a fill in the bar stops the hats (jam.html:443, 526).
    @Test func anOpenHatStopsAtTheNextHat() throws {
        var open = 0
        var toTheNextBar = 0
        for seed in 1...20 as ClosedRange<UInt64> {
            var run = jamRun(["groove", "trade", "hits", "groove"], seed: seed)
            run.amounts = ["drums": 1]
            run.run(bars: 52)
            let hats = run.notes.filter { $0.voice == "hat" || $0.voice == "hat-open" }
            let hatSteps = Set(hats.map { jamNearestStep($0.time) })
            for note in hats where note.voice == "hat-open" && jamNearestStep(note.time) < 51 * 16 {
                let step = jamNearestStep(note.time)
                let barEnd = (step / 16 + 1) * 16
                let next = (step + 1..<barEnd).first { hatSteps.contains($0) } ?? barEnd
                let release = try #require(note.release)
                #expect(abs(release - jamTime(ofStep: next)) <= 1e-6, "seed \(seed): \(note), next hat on step \(next)")
                open += 1
                if next == barEnd { toTheNextBar += 1 }
            }
        }
        #expect(open > 50 && toTheNextBar > 5, "\(open) \(toTheNextBar)")
    }

    @Test(arguments: [1, 2, 3] as [UInt64])
    func theBassRingsUntilItsNextNote(seed: UInt64) {
        var run = jamRun(["groove", "solo", "breakdown", "hits", "groove", "simmer"], seed: seed)
        run.run(bars: 77)
        let bass = run.notes.filter { $0.layer == "bass" }.sorted { $0.time < $1.time }
        #expect(bass.count > 300, "\(bass.count)")
        // A dead note rings out (jam.html:464).
        #expect(bass.filter { $0.voice == "bass-dead" }.allSatisfy { $0.release == nil })
        // The hold counts unswung steps (jam.html:551): a note on an odd step rings 10 ms past the next even step, and
        // the bass's push and jitter move each start by a few ms.
        for (note, next) in zip(bass, bass.dropFirst()) {
            guard let release = note.release else { continue }
            #expect(release <= next.time + 0.025, "\(note) before \(next)")
        }
    }

    @Test func clavAndKeysPlayTheVampsVoicing() throws {
        var run = jamRun(["groove", "simmer", "groove", "simmer"], seed: 2)
        run.amounts = ["clav": 0.8, "keys": 0.9]
        run.run(bars: 64)
        let barChords = keysChords(run.notes)
        #expect(barChords.count > 40, "\(barChords.count)")
        var chops = 0
        for (step, notes) in chords(run.notes, layer: "clav", lead: 0) {
            guard let chord = barChords[step / 16] else { continue }
            // The top notes of the voicing, an octave up (jam.html:557).
            let played = notes.compactMap(\.midi).sorted()
            #expect((2...4).contains(played.count))
            #expect(played == chord.voicing.suffix(played.count).map { $0 + 12 }, "step \(step)")
            chops += 1
        }
        #expect(chops > 100, "\(chops)")
        // Bar 64 starts the next simmer.
        for (step, notes) in chords(run.notes, layer: "keys", lead: 0.036) where step < 64 * 16 {
            let chord = try #require(barChords[step / 16], "step \(step)")
            // Simmer adds the root two octaves up (jam.html:565).
            let simmer = (16..<32).contains(step / 16) || (48..<64).contains(step / 16)
            let expected = chord.voicing + (simmer ? [chord.root + 24] : [])
            #expect(notes.compactMap(\.midi).sorted() == expected.sorted(), "step \(step)")
        }
    }

    @Test func theBassBrightnessFollowsVelocityAndEnergy() throws {
        var run = jamRun(["groove", "trade", "breakdown", "simmer"], seed: 4)
        run.run(bars: 56)
        let cutoffs = [500.0, 800, 1100, 1400]
        let bright = run.notes.filter { $0.voice.hasPrefix("bass-b") }
        #expect(bright.count > 200, "\(bright.count)")
        #expect(Set(bright.map(\.voice)).count >= 2)
        for note in bright {
            let bar = jamNearestStep(note.time - 0.006) / 16
            let cutoff = try 260 + 700 * note.velocity + 500 * energy(ofBar: bar, in: run)  // jam.html:460
            let nearest = cutoffs.indices.min { abs(cutoffs[$0] - cutoff) < abs(cutoffs[$1] - cutoff) }!
            #expect(note.voice == "bass-b\(nearest)", "\(note), cutoff \(cutoff)")
        }
    }

    @Test func theVampChangesOnlyOnASectionsFirstBar() {
        var allPlayed: Set<Int> = []
        for seed in 1...3 as ClosedRange<UInt64> {
            allPlayed.formUnion(vampsOfEachSection(seed: seed))
        }
        #expect(allPlayed.count > 1, "\(allPlayed)")
    }

    /// The vamp of each of seven Sections, from the bass roots.
    private func vampsOfEachSection(seed: UInt64) -> [Int] {
        let plan = ["groove", "simmer", "groove", "solo", "groove", "simmer", "groove"]
        var run = jamRun(plan, seed: seed)
        run.run(bars: 112)
        // The bass plays the chord's root on each bar's first step.
        var roots: [Int: Int] = [:]
        for note in run.notes where note.layer == "bass" && jamNearestStep(note.time) % 16 == 0 {
            roots[jamNearestStep(note.time) / 16] = note.midi
        }
        var played: [Int] = []
        for section in 0..<7 {
            // One vamp for the whole Section, its chords changing every `bars` bars (jam.html:243).
            let vamp = JamComposer.vamps.indices.first { index in
                let vamp = JamComposer.vamps[index]
                return (0..<16).allSatisfy {
                    roots[section * 16 + $0] == vamp.chords[$0 / vamp.bars % vamp.chords.count].root
                }
            }
            #expect(vamp != nil, "seed \(seed) section \(section)")
            played += vamp.map { [$0] } ?? []
        }
        // The prototype starts on the first vamp (jam.html:228).
        #expect(played.first == 0)
        return played
    }

    @Test func aCrashOpensEachSectionButBreakdownAndSimmer() {
        var run = jamRun(["groove", "solo", "breakdown", "hits", "simmer", "groove", "trade"])
        run.run(bars: 92)
        // Bar 92 starts the next trade.
        let crashes = run.notes.filter { $0.voice == "crash" && $0.time < 92 * jamBarSeconds - 0.1 }
        #expect(crashes.allSatisfy { $0.release == nil })
        // Solo, hits, groove and trade start on bars 16, 40, 60 and 76 (jam.html:525, 619).
        #expect(crashes.map { jamNearestStep($0.time) } == [16, 40, 60, 76].map { $0 * 16 })
    }

    @Test func playersSitOffTheBeatByTheirFeel() {
        var run = jamRun(["groove"], seed: 5)
        run.amounts = ["clav": 0.7, "keys": 0.9]
        run.run(bars: 64)
        // Each chord's first note, against its step (jam.html:197-198, 711).
        let offset = { (layer: String, lead: Double) -> (mean: Double, count: Int) in
            let firsts = chords(run.notes, layer: layer, lead: lead).filter { $0.key > 0 }.map { step, notes in
                notes.map(\.time).min()! - jamTime(ofStep: step)
            }
            return (firsts.reduce(0, +) / Double(firsts.count), firsts.count)
        }
        let keys = offset("keys", 0.036)
        let clav = offset("clav", 0)
        #expect(keys.count > 60 && clav.count > 200, "\(keys.count) \(clav.count)")
        #expect(abs(keys.mean - 0.012) <= 0.004, "\(keys.mean)")
        #expect(abs(clav.mean + 0.003) <= 0.004, "\(clav.mean)")
    }

    @Test func focusKeepsEnergyBetween045And060() {
        var run = jamRun(["groove", "solo", "trade", "groove"])
        run.purpose = .focus
        run.run(bars: 64)
        #expect(run.energies.allSatisfy { (0.45...0.6).contains($0) })
    }

    @Test func energyNeverRisesInSleep() {
        // The groove's energy of 0.5 is above the starting energy of 0.45.
        var run = jamRun(["groove", "simmer"])
        run.purpose = .sleep
        run.settlePerSecond = 1.0 / 120
        run.run(bars: 32)
        #expect(run.energies.count > 200)
        #expect(zip(run.energies, run.energies.dropFirst()).allSatisfy { $1 <= $0 })
    }

    /// Sleep goes to simmer after the first Section and stays there (design ruling on jam.html:582). Relax and Focus
    /// leave the pick to the conductor (jam.html:583-585).
    @Test func sleepGoesToSimmerAfterTheFirstSection() {
        let composer = JamComposer()
        for (section, settle) in [("groove", 0.0), ("simmer", 0.5), ("solo", 1.0)] {
            #expect(
                composer.nextSection(after: section, candidates: ["groove"], purpose: .sleep, settle: settle)
                    == "simmer")
        }
        for purpose in [Purpose.relax, .focus] {
            #expect(composer.nextSection(after: "groove", candidates: ["solo"], purpose: purpose, settle: 0) == nil)
        }
    }

    @Test func notesStayInsideTheWindowAndInTimeOrder() {
        var run = jamRun(["groove", "hits", "solo"])
        run.run(bars: 4, tick: 0.37)
        run.time += 7.3
        run.run(bars: 24, tick: 0.29)
        #expect(run.notes.count > 900, "\(run.notes.count)")
        for (window, output) in run.outputs {
            #expect(output.notes.allSatisfy { window.contains($0.time) })
            #expect(zip(output.notes, output.notes.dropFirst()).allSatisfy { $0.time <= $1.time })
        }
    }

    /// Review Focus 5: a window that splits a keys roll or a clav chop writes each note once, at the same time.
    @Test func twoTickSizesWriteTheSameNotes() {
        let notes = { (tick: Double) -> [Note] in
            var run = jamRun(["groove", "trade", "hits", "simmer"], seed: 3)
            run.run(bars: 40, tick: tick)
            // The last bar may be cut off at a different place.
            return run.notes.filter { $0.time < 39 * jamBarSeconds }.sorted {
                ($0.time, $0.layer, $0.voice, $0.midi ?? -1) < ($1.time, $1.layer, $1.voice, $1.midi ?? -1)
            }
        }
        let fine = notes(0.1)
        let coarse = notes(0.37)
        #expect(fine.count > 1500, "\(fine.count)")
        #expect(fine.count == coarse.count)
        for (a, b) in zip(fine, coarse) {
            #expect(a.voice == b.voice && a.midi == b.midi && a.velocity == b.velocity, "\(a) \(b)")
            #expect(abs(a.time - b.time) <= 1e-6, "\(a) \(b)")
            #expect(a.release == b.release, "\(a) \(b)")
        }
    }

    @Test func remixChangesThePatternsOnTheNextBarLineButNotTheVamp() {
        // Bar 2 is composed; bar 3 is odd, so no layer mutates on its line (jam.html:666-668).
        var run = jamRun(["groove"], seed: 7)
        run.run(bars: 2)
        let vamp = run.composer.vampIndex
        let patterns = run.composer.patterns
        run.composer.remix(using: &run.generator)
        #expect(run.composer.patterns == patterns)
        run.run(bars: 3)
        #expect(run.composer.vampIndex == vamp)
        for layer in [JamLayer.drums, .bass, .clav, .keys] {
            #expect(run.composer.patterns[layer] != patterns[layer], "\(layer)")
        }
    }

    /// A Remix in a Section's last bar cancels the vamp change that the bar queued (jam.html:678-679), so the vamp
    /// stays across the Remix. Bar 15 is composed and bar 16 is not when the clock reaches bar 15.
    @Test func aRemixInTheLastBarCancelsAQueuedVampChange() {
        var changed = 0
        for seed in 1...30 as ClosedRange<UInt64> {
            var baseline = jamRun(["groove", "groove"], seed: seed)
            baseline.run(bars: 15)
            let vamp = baseline.composer.vampIndex
            baseline.run(bars: 17)
            if baseline.composer.vampIndex != vamp { changed += 1 }
            var remixed = jamRun(["groove", "groove"], seed: seed)
            remixed.run(bars: 15)
            remixed.composer.remix(using: &remixed.generator)
            remixed.run(bars: 17)
            #expect(remixed.composer.vampIndex == vamp, "seed \(seed)")
        }
        #expect(changed > 0)
    }

    @Test func aLayerWhoseAmountChangesGetsANewPatternOnTheNextBarLine() {
        // Bar 2 is composed; bar 3 is odd, so no layer mutates on its line (jam.html:666-668).
        var run = jamRun(["groove"], seed: 2)
        run.run(bars: 2)
        let before = run.composer.patterns
        run.amounts["drums"] = 1
        run.tick()
        #expect(run.composer.patterns == before)
        run.run(bars: 3)
        let after = run.composer.patterns
        #expect(after[.drums] != before[.drums])
        for layer in JamLayer.allCases where layer != .drums {
            #expect(after[layer] == before[layer], "\(layer)")
        }
    }

    /// The keys' velocity is the prototype's `v` (jam.html:564), with no level folded in, so that it picks the
    /// recording the prototype's brightness asks for: in the hits, each stab is 0.8 x dyn x a humanize of 0.9 to 1.1.
    /// The tremolo's base gain of 0.82 (jam.html:386) is in the keys recordings.
    @Test(arguments: [1, 2, 3] as [UInt64])
    func theKeysVelocityIsThePrototypesVelocity(seed: UInt64) throws {
        var run = jamRun(["hits", "groove"], seed: seed)
        run.run(bars: 1)
        let dyn = 0.7 + 0.35 * run.energies[0]
        let keys = run.notes.filter { $0.layer == "keys" && $0.time < jamBarSeconds }
        let ratios = keys.map { $0.velocity / (0.8 * dyn) }

        #expect(keys.count >= 9, "\(keys.count)")
        #expect(ratios.allSatisfy { (0.9 - 1e-9...1.1 + 1e-9).contains($0) }, "\(ratios)")
        #expect(abs(ratios.reduce(0, +) / Double(ratios.count) - 1) < 0.05, "\(ratios)")
    }

    @Test func theJamComposerIsRegistered() {
        #expect(Composers.make(id: "jam") is JamComposer)
    }
}
