import Testing

@testable import Conductor

private let leads = ["guitar", "horn"]

/// The step to which a note belongs, counted from the run's start. The keys roll up to 64 ms behind their step.
private func runStep(of note: Note) -> Int { jamNearestStep(note.time - (note.layer == "keys" ? 0.036 : 0)) }

/// The bar in which a note starts.
private func bar(of note: Note) -> Int { runStep(of: note) / 16 }

/// The step of the bar on which a note starts.
private func step(of note: Note) -> Int { runStep(of: note) % 16 }

/// The leads that start a note in each bar.
private func leadsByBar(_ notes: [Note]) -> [Int: Set<String>] {
    Dictionary(grouping: notes.filter { leads.contains($0.layer) }, by: bar(of:)).mapValues { Set($0.map(\.layer)) }
}

/// Runs to the bar and records the vamp of each bar: the window that first reaches a bar's line composes that bar.
private func runRecordingVamps(_ run: inout ComposerRun<JamComposer>, bars: Int) -> [Int: Int] {
    var vamps: [Int] = []
    while run.clock.bar < bars {
        let count = run.outputs.count
        run.tick()
        if run.outputs.count > count { vamps.append(run.composer.vampIndex) }
    }
    var byBar: [Int: Int] = [:]
    for bar in 0...bars {
        let line = jamTime(ofStep: bar * 16)
        if let index = run.outputs.firstIndex(where: { $0.window.upperBound > line }) { byBar[bar] = vamps[index] }
    }
    return byBar
}

struct JamLeadTests {
    /// In a solo, only the soloist plays, with rests between its phrases (jam.html:339-350, 609, 614).
    @Test func aSoloHasOneLead() {
        var soloists: Set<String> = []
        for seed in 1...8 as ClosedRange<UInt64> {
            var run = jamRun(["solo", "groove"], seed: seed)
            run.run(bars: 16)
            let byBar = leadsByBar(run.notes.filter { $0.time < 16 * jamBarSeconds })
            let layers = byBar.values.reduce(into: Set<String>()) { $0.formUnion($1) }
            #expect(layers.count == 1, "seed \(seed): \(layers)")
            soloists.formUnion(layers)
            // The plan always has a rest (jam.html:348).
            #expect((0..<16).contains { byBar[$0] == nil }, "seed \(seed)")
        }
        #expect(soloists == Set(leads))
    }

    /// The caller plays two bars, then the other lead answers for two, and so on; an answer often echoes the call's
    /// rhythm (jam.html:648-657).
    @Test func inATradeTheLeadsTakeTurnsEveryTwoBars() throws {
        var echoes = 0
        for seed in 1...5 as ClosedRange<UInt64> {
            var run = jamRun(["trade", "groove"], seed: seed)
            run.run(bars: 16)
            let notes = run.notes.filter { leads.contains($0.layer) && $0.time < 16 * jamBarSeconds }
            let byBar = leadsByBar(notes)
            var turns: [String] = []
            for turn in 0..<8 {
                let first = try #require(byBar[2 * turn], "seed \(seed) bar \(2 * turn)")
                #expect(first.count == 1 && byBar[2 * turn + 1] == first, "seed \(seed) turn \(turn)")
                turns.append(first.first!)
            }
            #expect(zip(turns, turns.dropFirst()).allSatisfy { $0 != $1 }, "seed \(seed): \(turns)")
            let onsets = { (index: Int) in Set(notes.filter { bar(of: $0) == index }.map(step(of:))) }
            echoes += stride(from: 2, to: 16, by: 4).filter { onsets($0) == onsets($0 - 2) }.count
        }
        #expect(echoes > 3, "\(echoes)")
    }

    /// A phrase walks the Dorian scale of the vamp's key; the hits play voicing notes, which are on it too
    /// (jam.html:185-190, 673).
    @Test func leadNotesAreOnTheVampsDorianScale() {
        let plan = ["groove", "solo", "trade", "hits", "groove", "solo", "groove", "trade", "simmer", "solo"]
        let dorian = [0, 2, 3, 5, 7, 9, 10]  // jam.html:185
        var keys: Set<Int> = []
        for seed in 1...3 as ClosedRange<UInt64> {
            var run = jamRun(plan, seed: seed)
            run.amounts = ["guitar": 0.9, "horn": 0.9]
            let vamps = runRecordingVamps(&run, bars: 148)
            let notes = run.notes.filter { leads.contains($0.layer) }
            #expect(notes.count > 400, "seed \(seed): \(notes.count)")
            for note in notes {
                let key = JamComposer.vamps[vamps[bar(of: note)]!].key
                #expect(dorian.contains(MusicTheory.pitchClass(note.midi! - key)), "seed \(seed): \(note) on \(key)")
                keys.insert(key)
            }
        }
        #expect(keys.count > 1, "\(keys)")
    }

    /// Every part plays the figure's stabs together; the drums keep the eighths on the hats, and the last bar may
    /// fill into the next Section from step 8 (jam.html:254-263, 611, 673, 682-684).
    @Test(arguments: [1, 2, 3, 4, 5] as [UInt64])
    func theHitsSectionPlaysTheFigureTogether(seed: UInt64) throws {
        var run = jamRun(["groove", "hits", "groove"], seed: seed)
        run.run(bars: 21)
        let figure = Set(run.notes.filter { $0.layer == "bass" && bar(of: $0) == 16 }.map(step(of:)))
        #expect(JamComposer.figures.map(Set.init).contains(figure), "\(figure)")
        for hitsBar in 16..<20 {
            for layer in ["drums", "bass", "clav", "keys", "guitar", "horn"] {
                let notes = run.notes.filter { $0.layer == layer && bar(of: $0) == hitsBar }
                let fill = ["snare", "tom-0", "tom-1", "tom-2"]
                let stabs = notes.filter { note in
                    if layer == "drums", note.voice == "hat" { return false }
                    return !(layer == "drums" && hitsBar == 19 && step(of: note) >= 8 && fill.contains(note.voice))
                }
                let hats = notes.filter { $0.layer == "drums" && $0.voice == "hat" }
                #expect(hats.allSatisfy { step(of: $0) % 2 == 0 }, "bar \(hitsBar)")
                let steps = Set(stabs.map(step(of:)))
                if layer == "drums" {
                    #expect(steps.isSubset(of: figure), "bar \(hitsBar) \(layer): \(steps)")
                    if hitsBar < 19 { #expect(steps == figure, "bar \(hitsBar) \(layer): \(steps)") }
                } else {
                    #expect(steps == figure, "bar \(hitsBar) \(layer): \(steps)")
                }
            }
        }
    }

    /// A guitar note longer than 0.22 s and a horn note longer than 0.25 s have vibrato (jam.html:493, 507); a bend
    /// and a fall have their own voices. Each note has a release one time constant after its end, minus the
    /// renderer's fade (jam.html:497, 516), except a fall, whose voice holds the nearest length.
    @Test func longLeadNotesUseTheVibratoVoices() throws {
        var voices: Set<String> = []
        for seed in 1...3 as ClosedRange<UInt64> {
            var run = jamRun(["groove", "solo", "trade", "solo", "trade"], seed: seed)
            run.run(bars: 80)
            for note in run.notes where leads.contains(note.layer) {
                voices.insert(note.voice.hasPrefix("horn-fall-") ? "horn-fall" : note.voice)
                if note.voice.hasPrefix("horn-fall-") {
                    #expect(note.release == nil, "\(note)")
                    continue
                }
                let held = try #require(note.release, "\(note)") - note.time - 0.02
                switch note.voice {
                case "guitar": #expect(held <= 0.22, "\(note)")
                case "guitar-vib": #expect(held > 0.22, "\(note)")
                case "guitar-bend1", "guitar-bend2": #expect(held >= 0.28, "\(note)")
                case "horn": #expect(held <= 0.25, "\(note)")
                case "horn-vib": #expect(held > 0.25, "\(note)")
                default: Issue.record("unknown voice \(note)")
                }
            }
        }
        let expected = ["guitar", "guitar-vib", "guitar-bend1", "guitar-bend2", "horn", "horn-vib", "horn-fall"]
        #expect(voices == Set(expected))
        // The fall voices hold 0.3, 0.55 and 0.85 s.
        #expect(
            [0.2, 0.42, 0.45, 0.71, 1.2].map(JamComposer.fallVoice(holding:))
                == [30, 30, 55, 85, 85].map {
                    "horn-fall-\($0)"
                })
    }

    /// While the soloist rests, the band drops back and the hats skip the off-beats; an open hat then stops at the
    /// next hat that plays (jam.html:443, 538, 636-637).
    @Test func anOpenHatStopsAtTheNextHatThatPlaysWhileTheSoloistRests() throws {
        var open = 0
        var restBars = 0
        for seed in 1...20 as ClosedRange<UInt64> {
            var run = jamRun(["solo", "groove"], seed: seed)
            run.amounts = ["drums": 1]
            run.run(bars: 16)
            let byBar = leadsByBar(run.notes)
            let hats = run.notes.filter { $0.voice == "hat" || $0.voice == "hat-open" }
            let hatSteps = Set(hats.map { jamNearestStep($0.time) })
            for rest in (0..<15).filter({ byBar[$0] == nil }) {
                restBars += 1
                let inBar = hats.filter { bar(of: $0) == rest }
                #expect(inBar.allSatisfy { step(of: $0) % 2 == 0 }, "seed \(seed) bar \(rest)")
                for note in inBar where note.voice == "hat-open" {
                    let from = jamNearestStep(note.time)
                    let next = (from + 1..<(rest + 1) * 16).first { hatSteps.contains($0) } ?? (rest + 1) * 16
                    #expect(next % 2 == 0)
                    #expect(abs(try #require(note.release) - jamTime(ofStep: next)) <= 1e-6, "seed \(seed) \(note)")
                    open += 1
                }
            }
        }
        #expect(restBars > 20 && open > 5, "\(restBars) \(open)")
    }

    /// Review Focus 4: Remix in the middle of a Section changes the patterns on the next bar line, keeps the vamp,
    /// and forgets the motifs and the trade calls. Outside trade and hits, at most one lead plays a bar.
    @Test(arguments: [1, 2, 3] as [UInt64])
    func remixKeepsTheVampAndChangesThePatterns(seed: UInt64) {
        // Groove 0-15, solo 16-31, trade 32-47, groove 48-63, solo 64-79, hits 80-83, groove 84-99.
        var run = jamRun(["groove", "solo", "trade", "groove", "solo", "hits", "groove"], seed: seed)
        // Bar 5 is odd, so no layer mutates on its line (jam.html:666-668).
        run.run(bars: 4)
        let patterns = run.composer.patterns
        let vamp = run.composer.vampIndex
        run.composer.remix(using: &run.generator)
        run.run(bars: 5)
        for layer in [JamLayer.drums, .bass, .clav, .keys] {
            #expect(run.composer.patterns[layer] != patterns[layer], "seed \(seed) \(layer)")
        }
        run.run(bars: 15)
        #expect(run.composer.vampIndex == vamp)
        for remixBar in [22, 38, 70] {
            run.run(bars: remixBar)
            let vamp = run.composer.vampIndex
            #expect(!run.composer.motifs.isEmpty || !run.composer.tradeCalls.isEmpty, "seed \(seed) bar \(remixBar)")
            run.composer.remix(using: &run.generator)
            #expect(run.composer.motifs.isEmpty && run.composer.tradeCalls.isEmpty)
            run.run(bars: remixBar / 16 * 16 + 15)
            #expect(run.composer.vampIndex == vamp, "seed \(seed) bar \(remixBar)")
        }
        run.run(bars: 100)
        for (bar, layers) in leadsByBar(run.notes) where !(32..<48).contains(bar) && !(80..<84).contains(bar) {
            #expect(layers.count == 1, "seed \(seed) bar \(bar): \(layers)")
        }
    }
}
