import Foundation
import Testing

@testable import Conductor

/// The Drift Sections with the prototype's energies and next lists (drift.html:169-174). They last seconds.
private let driftSections: [String: Section] = Dictionary(
    uniqueKeysWithValues: [
        ("rising", 0.6, ["open", "open", "deep"]), ("open", 0.8, ["still", "deep", "rising"]),
        ("deep", 0.35, ["still", "rising", "open"]), ("still", 0.12, ["rising", "deep"]),
    ].map { id, energy, next in
        (id, Section(id: id, label: id, dialTargets: [:], next: next, bars: nil, energy: energy))
    })

/// The prototype's default Amounts (drift.html:161-164). The Pads have no Amount, so the conductor gives 0.
private let driftAmounts = ["pad": 0.0, "drone": 0.5, "bells": 0.4, "shimmer": 0.5]

/// Each layer's ELS gain times the bus gain 2 (drift.html:160-165, 209).
private let driftLayerGains = ["pad": 8.0, "drone": 1.4, "bells": 10.0, "shimmer": 12.0]

/// The Purpose's `slow` (drift.html:177-179), which the Scene file gives as `sectionScale`.
private let driftSlow: [Purpose: Double] = [.relax: 1, .focus: 1.6, .sleep: 1.3]

/// A `SecondsRun` of a `DriftComposer` with the prototype's Amounts and the named Sections at their start times. The
/// clock's tempo only sets the window: the composer counts seconds.
private func driftRun(
    _ schedule: [(Double, String)], purpose: Purpose = .relax, seed: UInt64 = 1
) -> SecondsRun<DriftComposer> {
    var run = SecondsRun(
        DriftComposer(), clock: MusicClock(bpm: 60, stepsPerBeat: 1, beatsPerBar: 4, swing: 0, startTime: 0),
        schedule: schedule.map { ($0.0, driftSections[$0.1]!) }, purpose: purpose, seed: seed)
    run.amounts = driftAmounts
    run.sectionScale = driftSlow[purpose]!
    return run
}

extension SecondsRun where C == DriftComposer {
    /// The chord that sounds at `time`: the composer's after the window that holds the time.
    fileprivate func chord(at time: Double) -> DriftChord {
        outputs.first { $0.window.contains(time) }!.composer.chord
    }

    /// The composer's chord after each window, at the window's end.
    fileprivate var chords: [(time: Double, chord: DriftChord)] {
        outputs.map { ($0.window.upperBound, $0.composer.chord) }
    }

    fileprivate var energies: [Double] { outputs.map(\.composer.energy) }

    /// The fade-out of the pad stack that sounds at `time`: the fade of the chord's change.
    fileprivate func padFade(at time: Double) -> Double {
        stacks(notes(on: "pad")).last { $0.time <= time }!.notes[0].hold!.fadeOut
    }

    fileprivate func releaseTimes(of layer: String) -> [Double] {
        releases.filter { $0.layer == layer }.map(\.time)
    }

    /// The latest gain the composer sent for the layer and voice.
    fileprivate func gain(_ layer: String, voice: String? = nil) -> Double? {
        outputs.last?.output.gains.last { $0.layer == layer && $0.voice == voice }?.gain
    }
}

/// The held notes of each chord stack of the layer, by start time.
private func stacks(_ notes: [Note]) -> [(time: Double, notes: [Note])] {
    Dictionary(grouping: notes, by: \.time).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
}

struct DriftComposerTests {
    @Test func theSceneFileNameMakesADriftComposer() {
        #expect(Composers.make(id: "drift") is DriftComposer)
    }

    @Test func aChordStackHasFiveHeldPadNotesInItsVoicing() throws {
        var run = driftRun([(0, "rising")], seed: 2)
        run.run(until: 2400)
        let pads = stacks(run.notes(on: "pad"))
        try #require(pads.count >= 8)
        // The first chord is D sus2 (drift.html:157) and fades in over 6 s.
        #expect(pads[0].time == 0)
        #expect(pads[0].notes.map(\.midi!).sorted() == [50, 57, 62, 64, 69])
        #expect(pads[0].notes.allSatisfy { $0.hold?.fadeIn == 6 })
        for (time, notes) in pads {
            let chord = run.chord(at: time)
            #expect(notes.count == 5)
            #expect(notes.map(\.midi!).sorted() == chord.quality.pad.map { chord.root + 12 + $0 })
            for note in notes {
                let interval = Double(note.midi! - chord.root - 12)
                #expect(note.voice == "pad" && note.release == nil && note.hold != nil)
                #expect(abs(note.velocity - (1 - interval / 40)) < 1e-12)
                #expect(abs(note.pan) == 0.45)
            }
        }
        #expect(Set(pads.map { run.chord(at: $0.time).quality }).count >= 4)
        #expect(Set(pads.map { run.chord(at: $0.time).root }).count >= 3)
    }

    @Test(arguments: [Purpose.relax, .focus])
    func aChordChangeReleasesTheOldStackOnceAndItsNotesCarryTheChordFade(purpose: Purpose) throws {
        var run = driftRun([(0, purpose == .relax ? "rising" : "open")], purpose: purpose, seed: 3)
        run.run(until: 240 * driftSlow[purpose]! + 5)
        let pads = stacks(run.notes(on: "pad"))
        try #require(pads.count == 2)
        let change = pads[1].time
        #expect(run.releaseTimes(of: "pad") == [change])
        #expect(run.releaseTimes(of: "shimmer") == [change])
        // The old stack fades out over the fade drawn when it started, 14 to 26 s times slow, and the new stack
        // fades in over the same time (drift.html:364).
        let slow = driftSlow[purpose]!
        let fade = try #require(pads[0].notes[0].hold?.fadeOut)
        #expect((14 * slow...26 * slow).contains(fade))
        #expect(pads[0].notes.allSatisfy { $0.hold?.fadeOut == fade })
        #expect(pads[1].notes.allSatisfy { $0.hold?.fadeIn == fade })
    }

    @Test func theDroneChangesOnlyWhenTheRootMoves() throws {
        var run = driftRun([(0, "rising")], seed: 4)
        run.run(until: 7200)
        let chords = run.chords
        let rootMoves = zip(chords, chords.dropFirst()).filter { $0.0.chord.root != $0.1.chord.root }
        let drones = stacks(run.notes(on: "drone"))
        try #require(rootMoves.count >= 4)
        #expect(run.releaseTimes(of: "pad").count > rootMoves.count)
        #expect(run.releaseTimes(of: "drone") == drones.dropFirst().map(\.time))
        #expect(drones.count == rootMoves.count + 1)
        let padStacks = stacks(run.notes(on: "pad"))
        for (index, (time, notes)) in drones.enumerated() {
            let root = run.chord(at: time).root
            #expect(notes.map(\.voice).sorted() == ["drone", "fifth"])
            #expect(notes.allSatisfy { $0.midi == root && $0.velocity == 0.85 && $0.release == nil })
            // The drone fades over 1.3 times the fade of the pad stack it starts with (drift.html:365, 369).
            let pad = try #require(padStacks.first { $0.time == time }?.notes[0].hold)
            let hold = try #require(notes[0].hold)
            #expect(abs(hold.fadeOut - 1.3 * pad.fadeOut) < 1e-9)
            // The first fades in over 1.3 × 6 s; each later one over the fade the drone before it fades out with.
            #expect(
                index == 0 ? abs(hold.fadeIn - 7.8) < 1e-9 : hold.fadeIn == drones[index - 1].notes[0].hold?.fadeOut)
        }
    }

    @Test func theFifthGainFollowsTheDronesAmount() {
        var run = driftRun([(0, "rising")])
        run.amounts["drone"] = 0.25
        run.run(until: 10)
        #expect(abs(run.gain("drone", voice: "fifth")! - 0.35) < 1e-12)
        run.amounts["drone"] = 0.8
        run.run(until: 20)
        #expect(abs(run.gain("drone", voice: "fifth")! - 1.12) < 1e-12)
    }

    @Test(arguments: [(Purpose.relax, "rising", 0.0), (.focus, "open", 0.0), (.sleep, "deep", 0.5)])
    func chordsChangeEvery120To240SecondsTimesSlowAndSettle(purpose: Purpose, section: String, settle: Double) {
        var run = driftRun([(0, section)], purpose: purpose, seed: 5)
        run.settle = settle
        run.run(until: 4000)
        let times = [0] + run.releaseTimes(of: "pad")
        let lengths = zip(times, times.dropFirst()).map { $1 - $0 }
        let scale = driftSlow[purpose]! * (1 + 2 * settle)
        #expect(lengths.count >= 4)
        // The chord changes on the first 0.25 s control step past its time.
        #expect(lengths.allSatisfy { $0 > 120 * scale && $0 <= 240 * scale + 0.25 }, "\(lengths)")
    }

    @Test func bellsStayInTheChordsPentatonicFromRootPlus36ToPlus58() {
        var run = driftRun([(0, "open")], seed: 6)
        run.amounts["bells"] = 0.9
        run.run(until: 3600)
        var checked = 0
        for bell in run.notes(on: "bells") {
            // A run of bells lasts at most 2.1 s, so the chord must hold from 3 s before the bell.
            let recent = run.chords.filter { $0.time >= bell.time - 3 && $0.time <= bell.time + 1 }.map(\.chord)
            guard let chord = recent.first, recent.allSatisfy({ $0 == chord }), let midi = bell.midi else { continue }
            #expect((chord.root + 36...chord.root + 58).contains(midi))
            #expect(chord.quality.scale.contains(MusicTheory.pitchClass(midi - chord.root)), "\(midi) in \(chord)")
            #expect(bell.voice == "bell" && bell.hold == nil)
            checked += 1
        }
        #expect(checked > 500)
    }

    /// Open in Relax aims the energy at 0.8, which it reaches within 2 minutes. Each bell or run of bells starts with
    /// a velocity of 0.56 or more; the later bells of a run are at most 0.55.
    @Test func bellsComeAtTheirRate() {
        var run = driftRun([(0, "open")], seed: 7)
        run.run(until: 120 + 1200)
        #expect(run.energies.last! > 0.79)
        let starts = run.notes(on: "bells").filter { $0.time >= 120 && $0.velocity > 0.555 }
        let perMinute = 0.5 * pow(40, 0.4) * (0.3 + 1.4 * 0.8) * 1.4
        #expect(abs(Double(starts.count) - perMinute * 20) < 0.2 * perMinute * 20, "\(starts.count)")
        #expect(run.notes(on: "bells").contains { $0.velocity <= 0.55 })
    }

    @Test func shimmerGlintsAreReleasedBeforeTheNextChordEnds() {
        var run = driftRun([(0, "open")], seed: 8)
        run.run(until: 3600)
        let glints = run.notes(on: "shimmer")
        #expect(glints.count > 500)
        for glint in glints {
            let chord = run.chord(at: glint.time)
            let partials = Set(chord.quality.pad.map { chord.root + 48 + $0 % 12 } + [chord.root + 60])
            #expect(partials.contains(glint.midi!))
            #expect(glint.velocity >= 0.3 && glint.velocity < 1)
            #expect(abs(glint.pan) <= 0.85)
            // Released at the partial's next decision, 3 to 9 s later (drift.html:416).
            let release = glint.release ?? .infinity
            #expect(release - glint.time >= 3 && release - glint.time < 9)
            // The prototype's time constant of 1.5 to 4 s is a fade of three times that (drift.html:415). A glint
            // released after the chord's time fades out over the chord's pad fade; the chord changes on the first
            // 0.25 s step past its time, so a glint released in the last step before the change may take either.
            let hold = glint.hold!
            #expect((4.5..<12).contains(hold.fadeIn))
            let change = run.releaseTimes(of: "pad").first { $0 > glint.time } ?? .infinity
            let chordFade = run.padFade(at: glint.time)
            if release > change {
                #expect(hold.fadeOut == chordFade)
            } else if release <= change - 0.25 {
                #expect(hold.fadeOut == hold.fadeIn)
            } else {
                #expect(hold.fadeOut == chordFade || hold.fadeOut == hold.fadeIn)
            }
        }
        // A chord change releases the shimmer layer with the pads.
        #expect(run.releaseTimes(of: "shimmer") == run.releaseTimes(of: "pad"))
        #expect(run.releaseTimes(of: "pad").count >= 10)
    }

    /// The old shimmer group fades with the chord (drift.html:368), so a glint that sounds across a change fades out
    /// over the change's pad fade, the same fade as the old pad stack.
    @Test func aGlintSoundingAtAChordChangeCarriesTheChordFade() throws {
        var run = driftRun([(0, "open")], seed: 8)
        run.run(until: 3600)
        let changes = run.releaseTimes(of: "pad")
        var checked = 0
        for change in changes {
            let across = run.notes(on: "shimmer").filter { $0.time < change && ($0.release ?? 0) > change }
            let oldStack = try #require(stacks(run.notes(on: "pad")).last { $0.time < change })
            for glint in across {
                #expect(glint.hold?.fadeOut == oldStack.notes[0].hold?.fadeOut)
                checked += 1
            }
        }
        #expect(checked >= 5)
    }

    /// Each layer's gain is the prototype's ELS gain times the bus gain 2 (drift.html:160-165, 209, 237), times the
    /// Section's level offset. The fifth's own gain, 1.4 times the drone's Amount, stays apart: it goes on top of the
    /// drone's.
    @Test func eachDriftLayerGainIsThePrototypesLayerGainTimesTheBusGain() {
        var run = driftRun([(0, "open")], seed: 9)
        run.run(until: 10)
        // Open sets no offset for the pad, the bells and the shimmer, and Sparkle 0.5 gives the shimmer a factor of 1.
        for (layer, factor) in driftLayerGains where layer != "drone" {
            #expect(abs(run.gain(layer)! - factor) < 1e-12, "\(layer)")
        }
        let droneDb = run.composer.layerDb["drone", default: 0]
        #expect(droneDb < -1)
        #expect(abs(run.gain("drone")! / (1.4 * pow(10, droneDb / 20)) - 1) < 1e-12)
        #expect(abs(run.gain("drone", voice: "fifth")! - 0.7) < 1e-12)
    }

    @Test func deepTurnsTheShimmerDown30dBInRelax() {
        var run = driftRun([(0, "open"), (60, "deep")], seed: 9)
        run.amounts["shimmer"] = 0.8
        let sparkle = 0.4 + 1.2 * 0.8
        run.run(until: 59)
        #expect(abs(run.gain("shimmer")! / driftLayerGains["shimmer"]! - sparkle) < 1e-6)
        run.run(until: 200)
        let offset = { (layer: String) in run.gain(layer)! / driftLayerGains[layer]! }
        #expect(abs(offset("shimmer") / (pow(10, -30.0 / 20) * sparkle) - 1) < 0.01)
        #expect(abs(offset("drone") / pow(10, 3.0 / 20) - 1) < 0.01)
        #expect(abs(offset("pad") / pow(10, -4.0 / 20) - 1) < 0.01)
    }

    @Test func sleepGoesDeepThenStillAndStays() {
        let composer = DriftComposer()
        let next = { (after: String, settle: Double) in
            composer.nextSection(after: after, candidates: ["rising"], purpose: .sleep, settle: settle)
        }
        #expect(next("rising", 0) == "deep")
        #expect(next("open", 0.5) == "deep")
        #expect(next("deep", 0.1) == "still")
        #expect(next("still", 0.5) == "still")
        #expect(next("still", 1) == "still")
        for purpose in [Purpose.relax, .focus] {
            #expect(composer.nextSection(after: "deep", candidates: ["still"], purpose: purpose, settle: 0) == nil)
        }
    }

    @Test func energyNeverRisesInSleep() {
        var run = driftRun([(0, "deep"), (150, "open"), (300, "still"), (450, "rising")], purpose: .sleep)
        run.settlePerSecond = 1.0 / 1200
        run.run(until: 600)
        let energies = run.energies
        #expect(zip(energies, energies.dropFirst()).allSatisfy { $1 <= $0 })
        #expect(energies.last! < energies.first! - 0.1)
    }

    /// The conductor picks the next Section from the current one's next list and the Purpose (drift.html:378-380);
    /// the composer leaves Focus to it. Focus Sections last 1.6 times 90 to 180 s.
    @Test func focusOnlyUsesRisingOpenAndStill() {
        var scene = musicScene()
        scene.dials = []
        scene.sections = driftSections.values.sorted { $0.id < $1.id }
        scene.start = "open"
        scene.sectionLength = 90...180
        scene.allowedSections = [.focus: ["rising", "open", "still"], .sleep: ["deep", "still"]]
        scene.music?.tempo = 60...60
        scene.music?.tempoDial = nil
        scene.music?.sectionScale = [.focus: 1.6, .sleep: 1.3]
        var conductor = SceneConductor(
            scene: scene, startTime: 0, generator: SeededGenerator(seed: 10), purpose: .focus,
            composer: DriftComposer())
        let reports = conductor.run(to: 10800).reports
        let sections = reports.map { String($0.line.split(separator: " ").last!) }
        #expect(Set(sections) == ["rising", "open", "still"])
        let times = reports.map(\.time)
        let lengths = zip(times, times.dropFirst()).map { $1 - $0 }
        #expect(lengths.count > 20)
        #expect(lengths.allSatisfy { (144 - 0.001...288.101).contains($0) })
    }

    @Test func notesComeOutInsideTheWindowInTimeOrderWhateverTheTickSize() {
        let schedule: [(Double, String)] = [(0, "rising"), (150, "open"), (300, "deep"), (450, "still")]
        var fine = driftRun(schedule, seed: 11)
        var coarse = driftRun(schedule, seed: 11)
        fine.run(until: 600, tick: 0.1)
        coarse.run(until: 600, tick: 1)
        for run in [fine, coarse] {
            for (window, output, _) in run.outputs {
                #expect(output.notes.allSatisfy { window.contains($0.time) })
                #expect(output.notes.map(\.time) == output.notes.map(\.time).sorted())
                #expect(output.releases.allSatisfy { window.contains($0.time) })
            }
        }
        #expect(Set(fine.notes.map(\.layer)) == ["pad", "drone", "bells", "shimmer"])
        // The fine run composes up to 1 s past 600 s, the coarse one up to 600 s.
        let until = { (run: SecondsRun<DriftComposer>) in run.notes.filter { $0.time < 599 } }
        #expect(until(fine) == until(coarse))
        let releasesUntil = { (run: SecondsRun<DriftComposer>) in run.releases.filter { $0.time < 599 } }
        #expect(releasesUntil(fine).count >= 4)
        #expect(releasesUntil(fine) == releasesUntil(coarse))
    }

    @Test func remixChangesTheChordPathButLeavesTheSoundingChord() throws {
        var plain = driftRun([(0, "rising")], seed: 12)
        var remixed = driftRun([(0, "rising")], seed: 12)
        plain.run(until: 30)
        remixed.run(until: 30)
        let chord = remixed.composer.chord
        let chordAt = remixed.composer.chordAt
        remixed.remix(to: driftSections["open"]!)
        plain.run(until: 3600)
        remixed.run(until: 3600)
        // Nothing fades at the Remix: the chord sounds on to its time.
        let firstRelease = try #require(remixed.releases.first)
        #expect(firstRelease.time > chordAt && firstRelease.time <= chordAt + 0.25)
        #expect(remixed.chord(at: chordAt - 1) == chord)
        #expect(remixed.notes(on: "pad").filter { $0.time > 0 && $0.time < chordAt }.isEmpty)
        let path = { (run: SecondsRun<DriftComposer>) in
            stacks(run.notes(on: "pad")).map { run.chord(at: $0.time) }
        }
        #expect(path(remixed).count >= 10)
        #expect(path(remixed).first == path(plain).first)
        #expect(path(remixed) != path(plain))
    }
}
