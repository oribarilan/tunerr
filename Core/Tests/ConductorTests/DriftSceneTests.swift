import Foundation
import Testing

@testable import Conductor

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The bundled Drift with its real manifest. The Conductor tests read no audio, so every clip counts as 1 s long.
private func drift() throws -> Scene {
    try Scene(
        json: Data(contentsOf: resources.appending(path: "Scenes/drift.json")),
        manifest: Data(contentsOf: resources.appending(path: "Audio/drift/manifest.json"))
    ) { _ in 1 }
}

@Test func driftLoadsFromTheBundle() throws {
    let scene = try drift()
    let music = try #require(scene.music)

    #expect(scene.title == "Drift")
    let fit =
        try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: resources.appending(path: "Scenes/drift.json")))
                as? [String: Any])["fit"] as? [String: Bool]
    #expect(fit == ["relax": true, "focus": true, "sleep": true])
    #expect(scene.start == "rising")
    #expect(music.composer == "drift" && Composers.make(id: music.composer) != nil)
    // Drift counts seconds: one fixed tempo and no Tempo Dial, so Tune has no Tempo row.
    #expect(music.tempo == 60...60 && music.tempoDial == nil)
    #expect(scene.dials.isEmpty)
    #expect(music.stepsPerBeat == 1 && music.beatsPerBar == 4 && music.swing == 0 && music.focusMinBars == nil)
    #expect(music.delay == nil)
    // drift.html:205.
    #expect(music.compressor == CompressorSetup(threshold: -16, headroom: 8, attack: 0.03, release: 0.4))
    // The composer's bus tone runs from 18000 Hz down to 18000 × 0.09 at full Sleep settle (405).
    #expect(music.busTone == 1620...18000)
    #expect(music.sectionScale == [.focus: 1.6, .sleep: 1.3])
    // The 9 s hall with a 6.5 s decay and its return at 0.8 (210-211).
    #expect(scene.space.seconds == 9 && scene.space.decay == 6.5 && scene.space.wet == 0.8)
    #expect(scene.sectionLength == 90...180)

    // drift.html:169-174. The Sections last seconds, not bars.
    let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
    for (id, energy, next) in [
        ("rising", 0.6, ["open", "open", "deep"]), ("open", 0.8, ["still", "deep", "rising"]),
        ("deep", 0.35, ["still", "rising", "open"]), ("still", 0.12, ["rising", "deep"]),
    ] {
        #expect(sections[id]?.bars == nil && sections[id]?.energy == energy, "\(id)")
        #expect(sections[id]?.next == next, "\(id)")
    }
    #expect(sections.count == 4)
    #expect(scene.allowedSections[.focus] == ["rising", "open", "still"])
    #expect(scene.allowedSections[.sleep] == ["deep", "still"])

    #expect(scene.elements.allSatisfy { if case .composed = $0.timing { true } else { false } })
    #expect(Set(scene.elements.map(\.id)) == Set(DriftComposer.layers.keys))
    let element = { (id: String) in scene.elements.first { $0.id == id }! }
    #expect(Set(element("pad").sound.variants.compactMap(\.voice)) == ["pad"])
    #expect(Set(element("drone").sound.variants.compactMap(\.voice)) == ["drone", "fifth"])
    #expect(Set(element("bells").sound.variants.compactMap(\.voice)) == ["bell"])
    #expect(Set(element("shimmer").sound.variants.compactMap(\.voice)) == ["shimmer"])
    for id in ["pad", "drone", "shimmer"] {
        let loops = element(id).sound.variants.map(\.loop)
        #expect(!loops.isEmpty && !loops.contains(false), "\(id)")
    }
    #expect(!element("bells").sound.variants.contains { $0.loop })
    #expect(scene.elements.allSatisfy { $0.delaySend == 0 })
    // The drone breathes: the prototype swings its 0.85 breath gain by 0.15 at 0.03 to 0.06 Hz (279, 285). The
    // velocity carries the 0.85 and the wobble averages 1, so its depth is 0.15 / 0.85.
    #expect(element("drone").tremolo == Tremolo(rate: 0.045, depth: 0.18))
    #expect(scene.elements.filter { $0.tremolo != nil }.map(\.id) == ["drone"])
    // SLEEP_DB plus the −9 dB fade of the whole bus (181, 406).
    for (id, db) in [("pad", 15.0), ("drone", 13), ("bells", 19), ("shimmer", 29)] {
        #expect(element(id).settleFadeDb == db, "\(id)")
    }
    // Each layer's vol, amount, dist and labels (160-165). The Pads have no Amount (design decision 7).
    #expect(element("pad").controls.amount == nil)
    for (id, name, volume, amount, distance, amountLabel, distanceLabel) in [
        ("pad", "Pads", 0.6, nil, 0.5, nil, "Space"), ("drone", "Drone", 0.55, 0.5, 0.3, "Fifth", "Space"),
        ("bells", "Bells", 0.5, 0.4, 0.5, "How often", "Distance"),
        ("shimmer", "Shimmer", 0.4, 0.5, 0.6, "Sparkle", "Haze"),
    ] as [(String, String, Double, Double?, Double, String?, String)] {
        let controls = element(id).controls
        #expect(element(id).name == name)
        #expect(controls.volume.initial == volume, "\(id)")
        #expect(controls.amount?.initial == amount && controls.amount?.label == amountLabel, "\(id)")
        #expect(controls.distance?.initial == distance && controls.distance?.label == distanceLabel, "\(id)")
    }
    // The pads, drone and shimmer go through the layer chain (236-240); each bell through its own note chain
    // (311-312). The far cutoffs are 18000 × 0.18 and 16000 × 0.12.
    #expect(
        music.distance
            == MusicDistance(sendNear: 0.08, sendFar: 0.88, cutoffNear: 18000, cutoffFar: 3240, dryFarDb: -12))
    for id in ["pad", "drone", "shimmer"] { #expect(element(id).musicDistance == music.distance, "\(id)") }
    #expect(
        element("bells").musicDistance
            == MusicDistance(sendNear: 0.15, sendFar: 0.85, cutoffNear: 16000, cutoffFar: 1920, dryFarDb: -14))
}

/// Each layer has a recording within 2 semitones of every note the composer gives it, over the roots 33 to 44: the
/// pads at `root + 12` plus the voicing (up to 19), the drone and fifth on the root, the bells from `root + 36` to
/// `root + 58`, and the shimmer from `root + 48` up to `root + 60`.
@Test func eachDriftLayerHasARecordingNearEveryNoteItPlays() throws {
    let scene = try drift()
    for (id, voice, range) in [
        ("pad", "pad", 45...75), ("drone", "drone", 33...44), ("drone", "fifth", 33...44), ("bells", "bell", 69...102),
        ("shimmer", "shimmer", 81...104),
    ] {
        let variants = try #require(scene.elements.first { $0.id == id }).sound.variants
        let pitches = variants.filter { $0.voice == voice }.compactMap(\.midi)
        for midi in range { #expect(pitches.contains { abs($0 - midi) <= 2 }, "\(id) \(voice) \(midi)") }
    }
}

/// The layer gain multiplies the level that the Volume sets, as the prototype's `vol² × gain` with the bus gain 2
/// (drift.html:209, 237): at equal Volume each level is the Volume squared times the layer gain, so the bells are
/// 10/1.4 as loud as the drone, and a Volume change scales the level by its square. The fifth's own gain, 1.4 times
/// the drone's Amount, goes on top of the drone's level. The check takes out the Section's level offset, so the
/// tolerance is Focus's 1.5 dB level movement.
@Test func aDriftLayersLevelIsItsVolumeSquaredTimesItsLayerGain() throws {
    let factors = ["pad": 8.0, "drone": 1.4, "bells": 10.0, "shimmer": 12.0]
    var scene = try drift()
    scene.start = "open"
    var conductor = SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: 5), purpose: .focus)
    for id in factors.keys { conductor.controls[id]?.set(.volume, to: 0.5) }
    var levels: [String: Double] = [:]
    var fifth: Double?
    var next = 0
    func run(to seconds: Double) {
        while next <= Int((seconds * 10).rounded()) {
            for command in conductor.advance(to: Double(next) / 10) {
                switch command {
                case .setLevel(let element, let level): levels[element] = level
                case .setNoteGain("drone", "fifth", let gain): fifth = gain
                default: break
                }
            }
            next += 1
        }
    }

    run(to: 20)
    let composer = try #require(conductor.musicState?.composer as? DriftComposer)
    for (id, factor) in factors {
        let offset = pow(10, composer.layerDb[id, default: 0] / 20)
        let db = 20 * log10(levels[id, default: 0] / (0.25 * factor * offset))
        #expect(abs(db) <= 1.6, "\(id): \(db) dB")
    }
    #expect(abs((fifth ?? 0) - 0.7) < 1e-12)

    let before = levels["bells", default: 0]
    conductor.controls["bells"]?.set(.volume, to: 1)
    run(to: 20.1)
    #expect(abs(20 * log10(levels["bells", default: 0] / before) - 20 * log10(4)) <= 0.2)
}
