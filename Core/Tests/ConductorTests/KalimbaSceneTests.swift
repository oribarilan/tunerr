import Foundation
import Testing

@testable import Conductor

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The bundled Kalimba with its real manifest. The Conductor tests read no audio, so every clip counts as 1 s long.
private func kalimba() throws -> Scene {
    try Scene(
        json: Data(contentsOf: resources.appending(path: "Scenes/kalimba.json")),
        manifest: Data(contentsOf: resources.appending(path: "Audio/kalimba/manifest.json"))
    ) { _ in 1 }
}

@Test func kalimbaLoadsFromTheBundle() throws {
    let scene = try kalimba()
    let music = try #require(scene.music)

    #expect(scene.title == "Kalimba")
    let fit =
        try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: resources.appending(path: "Scenes/kalimba.json")))
                as? [String: Any])["fit"] as? [String: Bool]
    #expect(fit == ["relax": true, "focus": true, "sleep": true])
    #expect(scene.start == "sparse")
    #expect(music.composer == "kalimba" && Composers.make(id: music.composer) != nil)
    // The composer takes its beat from one step's length, so a step is a beat and no step is swung.
    #expect(music.stepsPerBeat == 1 && music.beatsPerBar == 4 && music.swing == 0 && music.focusMinBars == nil)
    #expect(music.delay == nil)
    // kalimba.html:207.
    #expect(music.compressor == CompressorSetup(threshold: -16, headroom: 8, attack: 0.01, release: 0.3))
    // The composer's bus tone runs from 18000 Hz down to 18000 × 0.09 at full Sleep settle (430).
    #expect(music.busTone == 1620...18000)
    #expect(music.sectionScale == [.focus: 1.6, .sleep: 1.3])
    #expect(scene.space.seconds == 4.5 && scene.space.decay == 3.2 && scene.space.wet == 0.7)
    #expect(scene.sectionLength == 60...120)

    // The Tempo Dial reads 66 to 78 BPM and starts at 72.
    #expect(music.tempo == 66...78 && music.tempoDial == "tempo")
    let tempo = try #require(scene.dials.first { $0.id == "tempo" }?.user)
    #expect(music.bpm(dialValue: tempo.initial) == 72)
    #expect(tempo.words == (66...78).map { "\($0) BPM" })

    // kalimba.html:171-176. The Sections last seconds, not bars.
    let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
    for (id, energy, next) in [
        ("sparse", 0.3, ["flowing", "flowing", "rest"]), ("flowing", 0.6, ["layered", "sparse", "flowing", "rest"]),
        ("layered", 0.85, ["flowing", "sparse", "rest"]), ("rest", 0.1, ["sparse", "flowing"]),
    ] {
        #expect(sections[id]?.bars == nil && sections[id]?.energy == energy, "\(id)")
        #expect(sections[id]?.next == next, "\(id)")
    }
    #expect(sections.count == 4)
    #expect(scene.allowedSections[.focus] == ["sparse", "flowing"])
    #expect(scene.allowedSections[.sleep] == ["sparse", "rest"])

    #expect(scene.elements.allSatisfy { if case .composed = $0.timing { true } else { false } })
    #expect(Set(scene.elements.map(\.id)) == Set(KalimbaComposer.layers.keys))
    let element = { (id: String) in scene.elements.first { $0.id == id }! }
    for id in ["kalimba", "answer", "low"] { #expect(Set(element(id).sound.variants.compactMap(\.voice)) == ["tine"]) }
    #expect(Set(element("pad").sound.variants.compactMap(\.voice)) == ["pad-sine", "pad-tri"])
    let padLoops = element("pad").sound.variants.map(\.loop)
    #expect(!padLoops.isEmpty && !padLoops.contains(false))
    #expect(scene.elements.allSatisfy { $0.tremolo == nil && $0.delaySend == 0 })
    // SLEEP_DB plus the −8 dB fade of the whole bus (183, 431).
    for (id, db) in [("kalimba", 14.0), ("answer", 16), ("low", 14), ("pad", 13)] {
        #expect(element(id).settleFadeDb == db, "\(id)")
    }
    // Each layer's vol, amount, dist and labels (161-166).
    for (id, name, volume, amount, distance, amountLabel, distanceLabel) in [
        ("kalimba", "Kalimba", 0.7, 0.5, 0.3, "How busy", "Distance"),
        ("answer", "Answer", 0.55, 0.45, 0.5, "How often", "Distance"),
        ("low", "Low tines", 0.5, 0.4, 0.35, "How often", "Distance"), ("pad", "Pad", 0.45, 0.4, 0.5, "Glow", "Space"),
    ] {
        let controls = element(id).controls
        #expect(element(id).name == name)
        #expect(controls.volume.initial == volume, "\(id)")
        #expect(controls.amount?.initial == amount && controls.amount?.label == amountLabel, "\(id)")
        #expect(controls.distance?.initial == distance && controls.distance?.label == distanceLabel, "\(id)")
    }
    // The pad goes through the layer chain (241-243); each tine through its own note chain (271-272). The far cutoffs
    // are 18000 × 0.18 and 14000 × 0.15.
    #expect(
        music.distance
            == MusicDistance(sendNear: 0.08, sendFar: 0.88, cutoffNear: 18000, cutoffFar: 3240, dryFarDb: -12))
    #expect(element("pad").musicDistance == music.distance)
    let tine = MusicDistance(sendNear: 0.12, sendFar: 0.82, cutoffNear: 14000, cutoffFar: 2100, dryFarDb: -14)
    for id in ["kalimba", "answer", "low"] { #expect(element(id).musicDistance == tine, "\(id)") }
}

/// Each tine layer has a recording within 2 semitones of every note the composer gives it: the melody from G3 (55)
/// up two octaves from the highest root F♯4 (90), the answer an octave above (67 to 102), and the low tines from two
/// octaves below the lowest root (31) to a fourth below the highest (61).
@Test func eachKalimbaLayerHasATineNearEveryNoteItPlays() throws {
    let scene = try kalimba()
    for (id, range) in [("kalimba", 55...90), ("answer", 67...102), ("low", 31...61)] {
        let pitches = try #require(scene.elements.first { $0.id == id }).sound.variants.compactMap(\.midi)
        for midi in range { #expect(pitches.contains { abs($0 - midi) <= 2 }, "\(id) \(midi)") }
    }
}

/// The layer gain multiplies the level that the Volume sets, as the prototype's `vol² × gain` (kalimba.html:240): at
/// equal Volume each level is the Volume squared times the layer gain, so the low tines are 7/3 as loud as the
/// kalimba, a Volume change scales the level by its square, and after a Remix the level is still the new Volume
/// squared times the layer gain. The tolerance is Focus's 1.5 dB level movement plus a Section offset of up to 0.4 dB.
@Test func aKalimbaLayersLevelIsItsVolumeSquaredTimesItsLayerGain() throws {
    let factors = ["kalimba": 4.2, "answer": 7.0, "low": 9.8, "pad": 5.6]
    var conductor = SceneConductor(
        scene: try kalimba(), startTime: 0, generator: SeededGenerator(seed: 5), purpose: .focus)
    for id in factors.keys { conductor.controls[id]?.set(.volume, to: 0.5) }
    var levels: [String: Double] = [:]
    var next = 0
    func run(to seconds: Double) {
        while next <= Int((seconds * 10).rounded()) {
            for case .setLevel(let element, let level) in conductor.advance(to: Double(next) / 10) {
                levels[element] = level
            }
            next += 1
        }
    }
    func expectVolumeTimesGain(_ when: String, toleranceDb: Double) {
        for (id, factor) in factors {
            let volume = conductor.controls[id]?[.volume] ?? 0
            let db = 20 * log10(levels[id, default: 0] / (volume * volume * factor))
            #expect(abs(db) <= toleranceDb, "\(when) \(id): \(db) dB")
        }
    }

    run(to: 20)
    expectVolumeTimesGain("at Volume 0.5", toleranceDb: 2)

    let before = levels["low", default: 0]
    conductor.controls["low"]?.set(.volume, to: 1)
    run(to: 20.1)
    #expect(abs(20 * log10(levels["low", default: 0] / before) - 20 * log10(4)) <= 0.2)

    _ = conductor.remix()
    run(to: 21)
    expectVolumeTimesGain("after a Remix", toleranceDb: 2)
}
