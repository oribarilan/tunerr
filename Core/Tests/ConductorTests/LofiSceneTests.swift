import Foundation
import Testing

@testable import Conductor

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The bundled Lofi with its real manifest. The Conductor tests read no audio, so every clip counts as 1 s long.
private func lofi() throws -> Scene {
    try Scene(
        json: Data(contentsOf: resources.appending(path: "Scenes/lofi.json")),
        manifest: Data(contentsOf: resources.appending(path: "Audio/lofi/manifest.json"))
    ) { _ in 1 }
}

private func lofiConductor(_ purpose: Purpose, seed: UInt64 = 1) throws -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: try lofi(), startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
}

extension SceneConductor {
    /// Runs every tick up to `seconds` and returns each Section start after the first tick, with its time and settle.
    fileprivate mutating func sectionStarts(to seconds: Double) -> [(id: String, time: Double, settle: Double)] {
        var starts: [(id: String, time: Double, settle: Double)] = []
        var bar = musicState?.sectionEndBar
        for tick in 0...Int(seconds * 10) {
            let time = Double(tick) / 10
            _ = advance(to: time)
            if tick == 0 || musicState?.sectionEndBar != bar {
                starts.append((section.id, time, settle))
                bar = musicState?.sectionEndBar
            }
        }
        return starts
    }
}

@Test func lofiLoadsFromTheBundle() throws {
    let scene = try lofi()
    let music = try #require(scene.music)

    #expect(scene.title == "Lo-fi")
    #expect(scene.start == "intro")
    #expect(music.composer == "lofi" && Composers.make(id: music.composer) != nil)
    #expect(music.tempo == 70...90 && music.bpm(dialValue: 0.5) == 80)
    #expect(music.tempoDial == "tempo")
    #expect(scene.dials.first { $0.id == "tempo" }?.user?.initial == 0.5)
    #expect(music.stepsPerBeat == 4 && music.beatsPerBar == 4 && music.swing == 0.5 && music.focusMinBars == 24)
    #expect(music.delay == DelaySetup(steps: 3, feedback: 0.35, cutoff: 2200))
    #expect(music.compressor == CompressorSetup(threshold: -16, headroom: 8, attack: 0.01, release: 0.2))
    #expect(music.busTone == 2090...9000)

    let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
    for (id, bars, energy) in [
        ("intro", 8, 0.2), ("groove", 16, 0.5), ("variation", 16, 0.6), ("breakdown", 8, 0.25), ("back", 16, 0.65),
        ("drift", 8, 0.1),
    ] {
        #expect(sections[id]?.bars == bars && sections[id]?.energy == energy, "\(id)")
    }
    #expect(scene.allowedSections[.focus] == ["groove", "variation"])
    #expect(scene.allowedSections[.sleep] == ["groove", "breakdown", "drift"])

    // The composed Elements are the composer's layers, each with the voices the composer asks for.
    let composed = scene.elements.filter { if case .composed = $0.timing { true } else { false } }
    #expect(Set(composed.map(\.id)) == Set(LofiLayer.allCases.map(\.rawValue)))
    let voices: [String: Set<String>] = [
        "drums": ["kick", "snare", "snare-ghost"], "hats": ["hat", "hat-open"], "keys": ["keys"], "bass": ["bass"],
        "melody": ["melody"], "vinyl": ["pop"],
    ]
    for element in composed {
        #expect(Set(element.sound.variants.compactMap(\.voice)) == voices[element.id], "\(element.id)")
    }
    let beds = scene.elements.filter { if case .continuous = $0.timing { true } else { false } }
    #expect(beds.map(\.id).sorted() == ["vinyl-hiss", "vinyl-rumble"])

    let element = { (id: String) in scene.elements.first { $0.id == id }! }
    #expect(element("keys").tremolo == Tremolo(rate: 3.4, depth: 0.12))
    #expect(scene.elements.filter { $0.delaySend > 0 }.map(\.id) == ["melody"])
    // The melody's Echo: the delay send is 0.1 + 0.6 × Distance (lofi.html:352).
    #expect(element("melody").delaySend == 0.1 && element("melody").delaySendFar == 0.7)
    for (id, db) in [
        ("drums", 14.0), ("hats", 16), ("keys", 6), ("bass", 9), ("melody", 10), ("vinyl", 3), ("vinyl-hiss", 3),
        ("vinyl-rumble", 3),
    ] {
        #expect(element(id).settleFadeDb == db, "\(id)")
    }
    // Each layer's busy, dist, amt and dst (lofi.html:197-202).
    for (id, amount, distance, amountLabel, distanceLabel) in [
        ("drums", 0.4, 0.2, "Busy", "Room"), ("hats", 0.45, 0.25, "Busy", "Room"),
        ("keys", 0.45, 0.4, "Comping", "Space"), ("bass", 0.35, 0.1, "Walk", "Space"),
        ("melody", 0.35, 0.5, "How often", "Echo"), ("vinyl", 0.45, 0.3, "Crackle", "Muffle"),
    ] {
        let controls = element(id).controls
        #expect(controls.amount?.initial == amount && controls.amount?.label == amountLabel, "\(id)")
        #expect(controls.distance?.initial == distance && controls.distance?.label == distanceLabel, "\(id)")
    }
    // The layer send and low-pass (lofi.html:350-351). The vinyl sends nothing to the reverb.
    #expect(music.distance == MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800))
    for layer in LofiLayer.allCases where layer != .vinyl {
        #expect(element(layer.rawValue).musicDistance == music.distance, "\(layer)")
    }
    #expect(element("vinyl").musicDistance?.send(at: 1) == 0)
}

/// The composer gets each layer's Amount control, and a new Amount regenerates only that layer's pattern
/// (lofi.html:634).
@Test func theComposerGetsEachLayersAmount() throws {
    var conductor = try lofiConductor(.relax)
    for tick in 0...20 { _ = conductor.advance(to: Double(tick) / 10) }
    let before = try #require(conductor.musicState?.composer as? LofiComposer)
    #expect(
        before.mood.amounts == ["drums": 0.4, "hats": 0.45, "keys": 0.45, "bass": 0.35, "melody": 0.35, "vinyl": 0.45])

    conductor.controls["drums"]?.set(.amount, to: 0.9)
    _ = conductor.advance(to: 2.1)

    let after = try #require(conductor.musicState?.composer as? LofiComposer)
    #expect(after.mood.amounts["drums"] == 0.9)
    #expect(after.patterns[.drums] != before.patterns[.drums])
    // The vinyl and the melody get a new pattern every bar; the others only at a Section start, every fourth bar or
    // with a new Amount. Bar 1 is the window's new bar here.
    for layer in [LofiLayer.hats, .keys, .bass] {
        #expect(after.patterns[layer] == before.patterns[layer], "\(layer)")
    }
}

/// The darkest tone the composer can ask for is at energy 0 and full Sleep settle, and the brightest at energy 1
/// (lofi.html:355): the scene's range holds both.
@Test func theLofiBusToneRangeHoldsEveryToneTheComposerAsksFor() throws {
    let range = try #require(try lofi().music?.busTone)
    #expect(range.lowerBound == 3800 * (1 - 0.45))
    #expect(range.upperBound == 3800 + 5200)

    for purpose in [Purpose.relax, .sleep] {
        var conductor = try lofiConductor(purpose)
        var tones: [Double] = []
        for tick in 0...13000 {
            for case .setBusTone(let cutoff, _) in conductor.advance(to: Double(tick) / 10) { tones.append(cutoff) }
        }
        #expect(!tones.isEmpty && tones.allSatisfy(range.contains), "\(purpose)")
    }
}

/// Sleep walks groove, breakdown and drift by thirds of the settle, and stays in drift (the music-scenes spec).
@Test(arguments: 1...5 as ClosedRange<UInt64>)
func inSleepLofiWalksGrooveBreakdownDriftByThirdsOfTheSettle(seed: UInt64) throws {
    var conductor = try lofiConductor(.sleep, seed: seed)
    let starts = conductor.sectionStarts(to: 1300)

    var walk: [String] = []
    for start in starts where start.id != walk.last { walk.append(start.id) }
    #expect(walk == ["groove", "breakdown", "drift"], "\(starts.map(\.id))")
    let breakdown = try #require(starts.first { $0.id == "breakdown" })
    let drift = try #require(starts.first { $0.id == "drift" })
    // A Section is picked when the one before it starts, a 16-bar groove (0.04 of the settle) earlier.
    #expect((1.0 / 3...1.0 / 3 + 0.1).contains(breakdown.settle), "\(breakdown.settle)")
    #expect((2.0 / 3...2.0 / 3 + 0.1).contains(drift.settle), "\(drift.settle)")
}

@Test func inFocusLofiPlaysOnlyGrooveAndVariationForAtLeast24Bars() throws {
    var conductor = try lofiConductor(.focus)
    let starts = conductor.sectionStarts(to: 900)

    #expect(starts.allSatisfy { ["groove", "variation"].contains($0.id) })
    #expect(Set(starts.map(\.id)) == ["groove", "variation"])
    // 24 bars at 80 BPM.
    for (start, next) in zip(starts, starts.dropFirst()) {
        #expect(next.time - start.time >= 72 - 0.15, "\(start)")
    }
}

@Test func inRelaxLofiWalksTheWholeArc() throws {
    var conductor = try lofiConductor(.relax)
    let starts = conductor.sectionStarts(to: 3600)

    #expect(starts.first?.id == "intro")
    #expect(Set(starts.map(\.id)) == ["intro", "groove", "variation", "breakdown", "back", "drift"])
}

/// Breakdown is followed by back or drift, as in the prototype (lofi.html:212).
@Test(arguments: 1...5 as ClosedRange<UInt64>)
func inRelaxLofiNeverRepeatsTheBreakdown(seed: UInt64) throws {
    var conductor = try lofiConductor(.relax, seed: seed)
    let starts = conductor.sectionStarts(to: 3600).map(\.id)

    #expect(starts.filter { $0 == "breakdown" }.count >= 3)
    #expect(!zip(starts, starts.dropFirst()).contains { $0 == "breakdown" && $1 == "breakdown" }, "\(starts)")
}

/// The first advance can come long after `startTime`, as when the player's first step runs late: the clock then
/// starts one tick after that advance, and every note is on the 80 BPM grid from there.
@Test func aLateFirstAdvanceStartsTheClockOneTickAfterIt() throws {
    var conductor = try lofiConductor(.relax)
    var commands = conductor.advance(to: 7.05)
    #expect(conductor.musicState?.clock.bar == 0)
    #expect(abs((conductor.musicState?.clock.time(ofStep: 0) ?? 0) - 7.15) < 1e-9)
    for tick in 71...150 { commands += conductor.advance(to: Double(tick) / 10) }
    let notes = commands.compactMap { if case .play(let play) = $0 { play } else { nil } }

    #expect(!notes.isEmpty && notes.allSatisfy { $0.time >= 7.15 })
    // Each note starts on a step of the grid from 7.15 s, or up to the keys' roll later (vinyl pops fall anywhere in
    // a step).
    let grid = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.5, startTime: 7.15)
    for note in notes where note.element != "vinyl" {
        let step = grid.step(atOrAfter: note.time - 0.07)
        #expect(grid.time(ofStep: step) <= note.time + 0.006, "\(note.element) at \(note.time)")
    }
}

/// Remix moves each layer's Amount inside the Purpose's Remix range, keeps the Tempo and the Distances, and Undo
/// brings the Amounts back.
@Test func remixMovesLofiAmountsInsideThePurposeRange() throws {
    var conductor = try lofiConductor(.focus, seed: 4)
    conductor.userDials["tempo"] = 0.3
    for tick in 0...100 { _ = conductor.advance(to: Double(tick) / 10) }
    let before = conductor.controls

    let undo = conductor.remix()

    for layer in LofiLayer.allCases.map(\.rawValue) {
        let amount = try #require(conductor.controls[layer]?[.amount])
        #expect((0.30...0.65).contains(amount), "\(layer)")
        #expect(amount != before[layer]?[.amount], "\(layer)")
        #expect(conductor.controls[layer]?[.distance] == before[layer]?[.distance], "\(layer)")
    }
    #expect(conductor.userDials["tempo"] == 0.3)
    conductor.undo(undo)
    #expect(conductor.controls == before)
}

/// Remix in a music Scene moves only the composed layers: the vinyl beds keep their Volume, as in the prototype, whose
/// hiss and rumble follow the vinyl layer.
@Test(arguments: [Purpose.relax, .focus, .sleep])
func remixLeavesLofisVinylBeds(purpose: Purpose) throws {
    for seed in 1...10 as ClosedRange<UInt64> {
        var conductor = try lofiConductor(purpose, seed: seed)
        _ = conductor.advance(to: 1)
        let beds = ["vinyl-hiss", "vinyl-rumble"]
        let volumes = beds.map { conductor.controls[$0]?[.volume] }
        for _ in 0..<5 { _ = conductor.remix() }
        #expect(beds.map { conductor.controls[$0]?[.volume] } == volumes, "seed \(seed)")
    }
}

@Test func remixChangesTheLofiPatterns() throws {
    var conductor = try lofiConductor(.relax, seed: 3)
    for tick in 0...100 { _ = conductor.advance(to: Double(tick) / 10) }
    let before = try #require(conductor.musicState?.composer as? LofiComposer)

    _ = conductor.remix()

    let after = try #require(conductor.musicState?.composer as? LofiComposer)
    #expect(after.patterns != before.patterns)
    #expect(after.key == before.key)
}

/// A composed layer at Volume 0 sends no notes, as an event Element at Volume 0 does, but the composer goes on
/// writing it: every other layer plays the same notes as with the drums at their Volume.
@Test func aLofiLayerAtVolumeZeroSendsNoNotesAndTheOthersPlayOn() throws {
    func plays(drumsVolume: Double) throws -> [EventPlay] {
        var conductor = try lofiConductor(.focus)
        conductor.controls["drums"]?.set(.volume, to: drumsVolume)
        return (0...300).flatMap { conductor.advance(to: Double($0) / 10).plays }
    }
    let muted = try plays(drumsVolume: 0)
    let reference = try plays(drumsVolume: 0.8)

    #expect(reference.contains { $0.element == "drums" })
    #expect(!muted.contains { $0.element == "drums" })
    #expect(Set(muted.map(\.element)).isSuperset(of: ["hats", "keys", "bass"]))
    #expect(muted == reference.filter { $0.element != "drums" })
}

/// The player's first advance comes a little after the start. The clock starts one tick after it, so that bar 0's
/// first step is in the first window and ahead of the renderer: in Relax the intro's chord plays on it, and in Focus
/// the kick, the bass and the chord.
@Test(arguments: [0.02, 0.1])
func lofiPlaysTheFirstStepOfBarZero(firstAdvance: Double) throws {
    for (purpose, layers) in [(Purpose.relax, ["keys"]), (.focus, ["drums", "bass", "keys"])] {
        var conductor = try lofiConductor(purpose)
        var plays = conductor.advance(to: firstAdvance).plays
        let downbeat = try #require(conductor.musicState?.clock.time(ofStep: 0))
        for tick in 1...20 { plays += conductor.advance(to: firstAdvance + Double(tick) / 10).plays }

        #expect(abs(downbeat - (firstAdvance + 0.1)) < 1e-9, "\(purpose)")
        // The keys roll up to 6 ms after the step and then spread the chord; a kick or a bass note moves up to
        // 3 ms off it.
        let onStep = plays.filter { $0.time >= downbeat - 0.003 && $0.time < downbeat + 0.01 }
        #expect(Set(onStep.map(\.element)).isSuperset(of: layers), "\(purpose): \(onStep.map(\.element))")
    }
}
