import Foundation
import Testing

@testable import Conductor

/// The Kalimba Sections with the prototype's energies and next lists (kalimba.html:171-176). They last seconds, not
/// bars.
private let kalimbaSections: [String: Section] = Dictionary(
    uniqueKeysWithValues: [
        ("sparse", 0.3, ["flowing", "flowing", "rest"]), ("flowing", 0.6, ["layered", "sparse", "flowing", "rest"]),
        ("layered", 0.85, ["flowing", "sparse", "rest"]), ("rest", 0.1, ["sparse", "flowing"]),
    ].map { id, energy, next in
        (id, Section(id: id, label: id, dialTargets: [:], next: next, bars: nil, energy: energy))
    })

/// The prototype's default Amounts (kalimba.html:162-165).
private let kalimbaAmounts = ["kalimba": 0.5, "answer": 0.45, "low": 0.4, "pad": 0.4]

/// A `SecondsRun` of a `KalimbaComposer` at 72 BPM, 1 step per beat and 4 beats per bar, with the prototype's
/// Amounts and the named Sections at their start times.
private func kalimbaRun(
    _ schedule: [(Double, String)], purpose: Purpose = .relax, seed: UInt64 = 1
) -> SecondsRun<KalimbaComposer> {
    var run = SecondsRun(
        KalimbaComposer(), clock: MusicClock(bpm: 72, stepsPerBeat: 1, beatsPerBar: 4, swing: 0, startTime: 0),
        schedule: schedule.map { ($0.0, kalimbaSections[$0.1]!) }, purpose: purpose, seed: seed)
    run.amounts = kalimbaAmounts
    return run
}

extension SecondsRun where C == KalimbaComposer {
    /// The composer's energy after each window, at the window's start.
    fileprivate var energies: [(time: Double, energy: Double)] {
        outputs.map { ($0.window.lowerBound, $0.composer.energy) }
    }

    /// The composer's key after each window, at the window's end.
    fileprivate var keys: [(time: Double, key: KalimbaKey)] { outputs.map { ($0.window.upperBound, $0.composer.key) } }

    /// How many times the key changed from one window to the next.
    fileprivate var keyChanges: Int { zip(keys, keys.dropFirst()).filter { $0.0.key != $0.1.key }.count }
}

/// A composer that has composed its first window in the Section, with the Purpose.
private func startedComposer(
    in id: String, purpose: Purpose, using generator: inout SeededGenerator
) -> KalimbaComposer {
    var composer = KalimbaComposer()
    let context = ComposerContext(
        clock: MusicClock(bpm: 72, stepsPerBeat: 1, beatsPerBar: 4, swing: 0, startTime: 0), window: 0..<0.5,
        section: kalimbaSections[id]!, sectionEndBar: .max, nextSection: kalimbaSections[id]!, purpose: purpose,
        settle: 0, amounts: kalimbaAmounts)
    _ = composer.compose(context, using: &generator)
    return composer
}

private func isHome(_ midi: Int, key: KalimbaKey) -> Bool {
    [0, 7].contains(MusicTheory.pitchClass(midi - key.root))
}

private func isInScale(_ midi: Int, key: KalimbaKey) -> Bool {
    key.scale.steps.contains(MusicTheory.pitchClass(midi - key.root))
}

/// Every key the composer can play: the roots G3 to F♯4 (kalimba.html:158) in each scale.
private let allKeys = (55...66).flatMap { root in Pentatonic.allCases.map { KalimbaKey(root: root, scale: $0) } }

struct KalimbaComposerTests {
    @Test func theSceneFileNameMakesAKalimbaComposer() {
        #expect(Composers.make(id: "kalimba") is KalimbaComposer)
    }

    /// Each Section changes the key, so a note is checked against the key that held for the 30 s before it, which is
    /// longer than a phrase and its answer.
    @Test func everyMelodyNoteIsInTheSectionsScale() {
        let ids = ["sparse", "flowing", "layered", "rest"]
        var run = kalimbaRun((0..<20).map { (Double($0) * 60, ids[$0 % 4]) }, seed: 3)
        run.run(until: 1200)
        var checked = 0
        for note in run.notes {
            let recent = run.keys.filter { $0.time >= note.time - 30 && $0.time <= note.time + 1 }.map(\.key)
            guard let key = recent.first, recent.allSatisfy({ $0 == key }), let midi = note.midi else { continue }
            #expect(isInScale(midi, key: key), "\(note) in \(key)")
            checked += 1
        }
        #expect(checked > 150, "\(checked)")
        // Each key change releases the pad once.
        #expect(run.releases.count == run.keyChanges)
        #expect(run.releases.allSatisfy { $0.layer == "pad" })
        #expect(Set(run.keys.map(\.key.root)).count >= 3)
        #expect(Set(run.keys.map { "\($0.key.scale)" }).count >= 3)
    }

    @Test func aPhraseEndsOnTheRootOrTheFifth() {
        var generator = SeededGenerator(seed: 4)
        var composer = KalimbaComposer()
        for key in allKeys {
            for energy in [0.1, 0.5, 0.9] {
                composer.key = key
                composer.energy = energy
                for _ in 0..<20 {
                    let phrase = composer.nextPhrase(using: &generator)
                    let last = phrase.last!
                    #expect(isHome(last.midi, key: key), "\(phrase) in \(key)")
                    #expect(last.beats >= 2)
                    #expect(phrase.allSatisfy { (key.root...key.root + 24).contains($0.midi) })
                }
            }
        }
    }

    @Test func theAnswerIsAnOctaveAboveAndEndsAtHome() {
        var generator = SeededGenerator(seed: 5)
        var composer = KalimbaComposer()
        for key in allKeys {
            composer.key = key
            let notes = MusicTheory.scale(key: key.root, intervals: key.scale.steps, in: key.root + 12...key.root + 36)
            for _ in 0..<20 {
                let phrase = composer.nextPhrase(using: &generator)
                for canon in [false, true] {
                    let answer = composer.answer(to: phrase, canon: canon, using: &generator)
                    #expect(isHome(answer.last!.midi, key: key))
                    #expect(answer.allSatisfy { notes.contains($0.midi) })
                    // A canon plays the whole phrase; otherwise the answer takes its last 3 to 5 notes.
                    #expect(canon ? answer.count == phrase.count : answer.count <= phrase.count)
                    #expect(canon || answer.count == phrase.count || (3...5).contains(answer.count))
                    let source = phrase.suffix(answer.count)
                    for (note, from) in zip(answer.dropLast(), source) {
                        let octave = MusicTheory.nearestIndex(of: from.midi + 12, in: notes)
                        let index = MusicTheory.nearestIndex(of: note.midi, in: notes)
                        // A canon is the phrase an octave up; an answer may be one scale step off.
                        #expect(canon ? note.midi == from.midi + 12 : abs(index - octave) <= 1)
                        #expect(abs(note.velocity - from.velocity * 0.85) < 1e-12)
                        #expect(note.beats == from.beats)
                    }
                }
            }
        }
    }

    @Test(arguments: [
        ("layered", Purpose.relax, true), ("layered", .focus, false), ("layered", .sleep, false),
        ("flowing", .relax, false), ("sparse", .relax, false),
    ])
    func aCanonOnlyHappensInLayeredWithRelax(section: String, purpose: Purpose, canons: Bool) {
        var generator = SeededGenerator(seed: 6)
        var composer = startedComposer(in: section, purpose: purpose, using: &generator)
        var canonCount = 0
        var answerCount = 0
        for _ in 0..<300 {
            let plan = composer.planPhrase(at: composer.nextPhraseAt, using: &generator)
            if !plan.answer.isEmpty { answerCount += 1 }
            guard plan.canon else { continue }
            canonCount += 1
            // The canon starts 2 beats after the phrase and plays all of it.
            let beat = KalimbaComposer.beat(bpm: 72, energy: composer.energy, settle: 0)
            #expect(plan.answer.count == plan.melody.count)
            #expect(abs(plan.answer[0].time - plan.melody[0].time - 2 * beat) < 0.025)
        }
        #expect(answerCount > 30)
        #expect(canons ? canonCount > 10 : canonCount == 0)
    }

    @Test func theBeatFollowsTheTempoDialEnergyAndSettle() {
        let beat = KalimbaComposer.beat
        #expect(abs(beat(72, 0.5, 0) - 60.0 / 72) < 1e-12)
        #expect(abs(beat(66, 0.5, 0) - 60.0 / 66) < 1e-12)
        // Energy moves the tempo from 0.92 to 1.08 times the Dial's.
        #expect(abs(beat(72, 0, 0) - 60 / (72 * 0.92)) < 1e-12)
        #expect(abs(beat(72, 1, 0) - 60 / (72 * 1.08)) < 1e-12)
        // At settle 1 the tempo is 25% lower, so the beat is 1 / 0.75 times as long.
        #expect(abs(beat(72, 0.5, 1) / beat(72, 0.5, 0) - 1 / 0.75) < 1e-12)
    }

    /// Review Focus 5. The Tempo moves when the next phrase starts just past the bar line where the clock takes the
    /// new tempo. A window that starts before that line plans the phrase, yet the phrase takes the new beat. Both runs
    /// draw the same numbers, so every note planned before keeps its time, the phrase starts where it would have, and
    /// its notes spread by the ratio of the beats.
    @Test func aTempoChangeKeepsThePlannedNotesAndTheNextPhraseUsesTheNewBeat() throws {
        var steady = kalimbaRun([(0, "flowing")], seed: 7)
        var moved = kalimbaRun([(0, "flowing")], seed: 7)
        var edge: Double?
        while edge == nil, steady.time < 300 {
            var clock = steady.clock
            clock.advance(to: steady.time)
            let line = clock.time(ofStep: (clock.bar + 1) * clock.stepsPerBar)
            let next = steady.composer.nextPhraseAt
            // A 0.25 s tick composes up to 1 s ahead, so a phrase less than 0.75 s past the line is planned before
            // the clock reaches the line.
            if steady.time > 10, steady.composedUntil <= line, next > line, next < line + 0.7 {
                edge = next
            } else {
                steady.tick(0.25)
                moved.tick(0.25)
            }
        }
        let start = try #require(edge)
        moved.setTempo(66)
        steady.run(until: start + 60)
        moved.run(until: start + 60)
        let line = try #require(moved.tempoLine)
        #expect(start > line && start < line + 0.75)
        #expect(moved.notes.filter { $0.time < start } == steady.notes.filter { $0.time < start })
        let before = steady.notes(on: "kalimba")
        let after = moved.notes(on: "kalimba")
        let first = try #require(before.indices.first { $0 < after.count && before[$0] != after[$0] })
        // The first note of the phrase is the same in both runs, at its start or up to 10 ms late; the second moves.
        #expect(first > 0)
        #expect(after[first - 1].time >= start && after[first - 1].time < start + 0.011)
        let steadyGap = before[first].time - before[first - 1].time
        let movedGap = after[first].time - after[first - 1].time
        #expect(abs((movedGap - steadyGap) / steadyGap - (72.0 / 66 - 1)) < 0.006)
    }

    @Test func aNewSectionChangesTheKeyAndReleasesThePadOnce() throws {
        var run = kalimbaRun([(0, "sparse"), (30, "flowing")], seed: 8)
        run.run(until: 70)
        let pad = run.notes(on: "pad")
        let release = try #require(run.releases.first)
        #expect(run.releases.count == 1)
        #expect(release.layer == "pad")
        #expect(release.time > 30 && release.time < 50)
        try #require(pad.count == 8)
        let (first, second) = (Array(pad.prefix(4)), Array(pad.suffix(4)))
        let key = run.composer.key
        #expect(key != KalimbaKey(root: 62, scale: .major))
        #expect(first.allSatisfy { $0.time == 0 && $0.hold?.fadeIn == 5 })
        #expect(second.allSatisfy { $0.time == release.time })
        let fadeOut = try #require(first[0].hold?.fadeOut)
        #expect((6...10).contains(fadeOut))
        // The new stack fades in over the fade that the old one fades out with.
        #expect(second.allSatisfy { $0.hold?.fadeIn == fadeOut && (6...10).contains($0.hold!.fadeOut) })
        let midis = second.map(\.midi!)
        #expect(Array(midis.prefix(3)) == [key.root - 24, key.root - 12, key.root - 5])
        #expect([1, 2].map { key.root + key.scale.steps[$0] }.contains(midis[3]))
        #expect(second.map(\.voice) == ["pad-sine", "pad-tri", "pad-tri", "pad-tri"])
        #expect(second.map(\.velocity) == [0.5, 1, 0.8, 0.5])
        #expect(second.allSatisfy { abs($0.pan) <= 0.25 && $0.release == nil })
    }

    @Test func theSameSectionAgainKeepsTheKeyAndThePad() {
        var run = kalimbaRun([(0, "sparse"), (30, "sparse")], seed: 8)
        run.run(until: 70)
        #expect(run.releases.isEmpty)
        #expect(run.notes(on: "pad").count == 4)
        #expect(run.composer.key == KalimbaKey(root: 62, scale: .major))
    }

    /// Focus allows Sparse (0.3) and Flowing (0.6), so the energy aims at 0.5 + (energy − 0.5) × 0.4: 0.42 or 0.54.
    /// It starts at Flowing's 0.6 and eases with a 15 s time constant.
    @Test func focusKeepsEnergyBetween042And054() {
        var run = kalimbaRun((0..<6).map { (Double($0) * 100, $0 % 2 == 0 ? "flowing" : "sparse") }, purpose: .focus)
        run.run(until: 600)
        let late = run.energies.filter { $0.time >= 120 }.map(\.energy)
        #expect(late.allSatisfy { $0 >= 0.42 - 1e-3 && $0 <= 0.54 + 1e-3 })
        #expect(late.min()! < 0.43 && late.max()! > 0.53)
    }

    @Test func sleepGoesFromSparseToRestAndStays() {
        let composer = KalimbaComposer()
        let next = { (after: String, settle: Double) in
            composer.nextSection(after: after, candidates: ["flowing"], purpose: .sleep, settle: settle)
        }
        #expect(next("sparse", 0.2) == "sparse")
        #expect(next("sparse", 0.6) == "rest")
        #expect(next("sparse", 1.0) == "rest")
        #expect(next("rest", 0.2) == "rest")
        #expect(composer.nextSection(after: "sparse", candidates: ["flowing"], purpose: .relax, settle: 0) == nil)
    }

    @Test func energyNeverRisesInSleep() {
        var run = kalimbaRun(
            [(0, "sparse"), (60, "layered"), (150, "rest"), (240, "flowing"), (330, "sparse")], purpose: .sleep)
        run.settlePerSecond = 1.0 / 1200
        run.run(until: 600)
        let energies = run.energies.map(\.energy)
        #expect(zip(energies, energies.dropFirst()).allSatisfy { $1 <= $0 })
        #expect(energies.last! < energies.first! - 0.1)
    }

    @Test(arguments: [(0.0, Purpose.relax, 0.0), (1.0, .relax, 0.0), (0.0, .sleep, 1.0), (1.0, .sleep, 1.0)])
    func glowStaysBetween80And6000Hz(glow: Double, purpose: Purpose, settle: Double) {
        var run = kalimbaRun([(0, "layered"), (100, "rest")], purpose: purpose, seed: 9)
        run.amounts["pad"] = glow
        run.settle = settle
        run.run(until: 200)
        let tones = run.outputs.compactMap { $0.output.tones["pad"] }
        #expect(tones.count == run.outputs.count)
        #expect(tones.allSatisfy { (80...6000).contains($0) })
        #expect(Set(tones).count > 20)
    }

    @Test func notesComeOutInsideTheWindowInTimeOrderWhateverTheTickSize() {
        let schedule: [(Double, String)] = [(0, "layered"), (40, "flowing"), (80, "sparse"), (120, "rest")]
        var fine = kalimbaRun(schedule, seed: 10)
        var coarse = kalimbaRun(schedule, seed: 10)
        fine.run(until: 180, tick: 0.1)
        coarse.run(until: 180, tick: 1)
        for run in [fine, coarse] {
            for (window, output, _) in run.outputs {
                #expect(output.notes.allSatisfy { window.contains($0.time) })
                #expect(output.notes.map(\.time) == output.notes.map(\.time).sorted())
            }
        }
        #expect(fine.notes.count > 100)
        #expect(Set(fine.notes.map(\.layer)) == ["kalimba", "answer", "low", "pad"])
        // The fine run composes up to 1 s past 180 s, the coarse one up to 180 s.
        let until = { (run: SecondsRun<KalimbaComposer>) in run.notes.filter { $0.time < 179 } }
        #expect(until(fine) == until(coarse))
        #expect(fine.releases.count >= 2)
        #expect(fine.releases == coarse.releases)
    }

    @Test func remixChangesThePhrasesButNotTheKey() {
        var plain = kalimbaRun([(0, "sparse")], seed: 11)
        var sameSection = kalimbaRun([(0, "sparse")], seed: 11)
        var newSection = kalimbaRun([(0, "sparse")], seed: 11)
        plain.run(until: 25)
        sameSection.run(until: 25)
        newSection.run(until: 25)
        let key = newSection.composer.key
        sameSection.remix(to: kalimbaSections["sparse"]!)
        newSection.remix(to: kalimbaSections["flowing"]!)
        plain.run(until: 60)
        sameSection.run(until: 60)
        newSection.run(until: 60)
        let later = { (run: SecondsRun<KalimbaComposer>) in run.notes(on: "kalimba").filter { $0.time > 26 } }
        #expect(!later(sameSection).isEmpty)
        #expect(later(sameSection) != later(plain))
        #expect(sameSection.composer.key == key)
        #expect(newSection.composer.sectionID == "flowing")
        #expect(newSection.composer.key == key)
        #expect(newSection.releases.isEmpty)
    }

    /// Each layer's gain is the prototype's ELS gain times the bus gain 1.4 (kalimba.html:161-166, 211, 240), times the
    /// Section's level offset: 1 in Sparse, and in Rest the offsets −3 dB for the kalimba, −6 dB for the answer and +2 dB
    /// for the pad.
    @Test func eachKalimbaLayerGainIsThePrototypesLayerGainTimesTheBusGain() {
        var generator = SeededGenerator(seed: 1)
        var composer = startedComposer(in: "sparse", purpose: .relax, using: &generator)
        let factors = ["kalimba": 4.2, "answer": 7.0, "low": 9.8, "pad": 5.6]
        var gains: [String: Double] = [:]
        for second in 0..<120 {
            let context = ComposerContext(
                clock: MusicClock(bpm: 72, stepsPerBeat: 1, beatsPerBar: 4, swing: 0, startTime: 0),
                window: Double(second)..<Double(second + 1), section: kalimbaSections[second < 1 ? "sparse" : "rest"]!,
                sectionEndBar: .max, nextSection: kalimbaSections["rest"]!, purpose: .relax, settle: 0,
                amounts: kalimbaAmounts)
            let output = composer.compose(context, using: &generator)
            for gain in output.gains where gain.voice == nil { gains[gain.layer] = gain.gain }
            if second == 0 {
                for (layer, factor) in factors { #expect(abs(gains[layer, default: 0] - factor) < 1e-9, "\(layer)") }
            }
        }
        // After two minutes in Rest the offsets have eased in with their 5 s time constant.
        for (layer, db) in [("kalimba", -3.0), ("answer", -6), ("low", 0), ("pad", 2)] {
            let expected = factors[layer]! * pow(10, db / 20)
            #expect(abs(gains[layer, default: 0] / expected - 1) < 0.01, "\(layer): \(gains[layer, default: 0])")
        }
    }
}
