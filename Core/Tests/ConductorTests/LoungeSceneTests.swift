import Foundation
import Testing

@testable import Conductor

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The bundled Lounge with its real manifest. The Conductor tests read no audio, so every clip counts as 1 s long.
private func lounge() throws -> Scene {
    try Scene(
        json: Data(contentsOf: resources.appending(path: "Scenes/lounge.json")),
        manifest: Data(contentsOf: resources.appending(path: "Audio/lounge/manifest.json"))
    ) { _ in 1 }
}

private func loungeConductor(_ purpose: Purpose, seed: UInt64 = 1) throws -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: try lounge(), startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
}

extension SceneConductor {
    /// Runs every tick up to `seconds` and returns each Section start after the first tick, with its time and settle.
    fileprivate mutating func loungeSectionStarts(to seconds: Double) -> [(id: String, time: Double, settle: Double)] {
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

@Test func loungeLoadsFromTheBundle() throws {
    let scene = try lounge()
    let music = try #require(scene.music)

    #expect(scene.title == "Lounge")
    #expect(scene.start == "intro")
    #expect(music.composer == "lounge" && Composers.make(id: music.composer) != nil)
    #expect(music.tempo == 110...140 && music.tempoDial == "tempo")
    #expect(music.stepsPerBeat == 2 && music.beatsPerBar == 8 && music.swing == 0.06 && music.focusMinBars == 16)
    #expect(music.delay == nil)
    #expect(music.compressor == CompressorSetup(threshold: -16, headroom: 8, attack: 0.01, release: 0.2))
    #expect(music.busTone == 11000...11000)
    #expect(scene.space.seconds == 1.9 && scene.space.decay == 3.5 && scene.space.wet == 1)

    let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
    for (id, bars, energy, next) in [
        ("intro", 4, 0.25, ["verse"]), ("verse", 12, 0.5, ["bridge", "verse", "solo"]),
        ("bridge", 8, 0.6, ["verse", "solo"]), ("solo", 12, 0.78, ["verse", "calm", "bridge"]),
        ("calm", 8, 0.2, ["intro", "verse", "hush"]), ("hush", 8, 0.06, ["intro"]),
    ] as [(String, Int, Double, [String])] {
        #expect(sections[id]?.bars == bars && sections[id]?.energy == energy, "\(id)")
        #expect(sections[id]?.next == next, "\(id)")
    }
    #expect(scene.allowedSections[.focus] == ["verse", "bridge"])
    #expect(scene.allowedSections[.sleep] == ["verse", "calm", "hush"])
    #expect(scene.elements.allSatisfy { if case .composed = $0.timing { true } else { false } })
    #expect(Set(scene.elements.map(\.id)) == Set(LoungeLayer.allCases.map(\.rawValue)))

    let voices: [String: Set<String>] = [
        "brushes": ["kick", "tap", "sweep-110a", "sweep-110b", "sweep-124a", "sweep-124b", "sweep-140a", "sweep-140b"],
        "rim": ["rim"], "guitar": ["guitar"], "bass": ["bass"], "vibes": ["vibes"],
    ]
    let element = { (id: String) in scene.elements.first { $0.id == id }! }
    for id in voices.keys { #expect(Set(element(id).sound.variants.compactMap(\.voice)) == voices[id], "\(id)") }
    #expect(element("vibes").tremolo == Tremolo(rate: 5.2, depth: 0.2))
    #expect(scene.elements.filter { $0.tremolo != nil }.map(\.id) == ["vibes"])
    #expect(scene.elements.allSatisfy { $0.delaySend == 0 })
    for (id, db) in [("brushes", 14.0), ("rim", 14), ("guitar", 6), ("bass", 8), ("vibes", 9)] {
        #expect(element(id).settleFadeDb == db, "\(id)")
    }
    // Each layer's busy, dist, amt and dst (lounge.html:199-203).
    for (id, amount, distance, amountLabel, distanceLabel) in [
        ("brushes", 0.4, 0.3, "Busy", "Room"), ("rim", 0.3, 0.3, "Busy", "Room"),
        ("guitar", 0.5, 0.25, "Comping", "Room"), ("bass", 0.35, 0.15, "Walk", "Room"),
        ("vibes", 0.45, 0.45, "Phrases", "Space"),
    ] {
        let controls = element(id).controls
        #expect(controls.amount?.initial == amount && controls.amount?.label == amountLabel, "\(id)")
        #expect(controls.distance?.initial == distance && controls.distance?.label == distanceLabel, "\(id)")
    }
    // The layer send and low-pass (lounge.html:347-348).
    #expect(music.distance == MusicDistance(sendNear: 0.04, sendFar: 0.59, cutoffNear: 18000, cutoffFar: 2160))
    for layer in LoungeLayer.allCases { #expect(element(layer.rawValue).musicDistance == music.distance, "\(layer)") }
}

@Test func theLoungeTempoDialReads124BPM() throws {
    let scene = try lounge()
    let music = try #require(scene.music)
    let tempo = try #require(scene.dials.first { $0.id == "tempo" }?.user)

    #expect(abs(music.bpm(dialValue: tempo.initial) - 124) < 0.01)
    #expect(tempo.words.count == 31 && tempo.words.first == "110 BPM" && tempo.words.last == "140 BPM")
}

/// The player's first advance comes a little after the start, and the clock starts one tick after it, so that bar 0's
/// first step is in the first window: in Relax the intro's bass root plays on it.
@Test(arguments: [0.02, 0.1])
func loungePlaysTheFirstStepOfBarZero(firstAdvance: Double) throws {
    var conductor = try loungeConductor(.relax)
    var plays = conductor.advance(to: firstAdvance).plays
    let downbeat = try #require(conductor.musicState?.clock.time(ofStep: 0))
    for tick in 1...20 { plays += conductor.advance(to: firstAdvance + Double(tick) / 10).plays }

    #expect(abs(downbeat - (firstAdvance + 0.1)) < 1e-9)
    let onStep = plays.filter { $0.time >= downbeat - 0.01 && $0.time < downbeat + 0.05 }
    #expect(Set(onStep.map(\.element)).contains("bass"), "\(onStep.map(\.element))")
}

/// Sleep walks verse, calm and hush by thirds of the settle, and stays in hush (the music-scenes spec).
@Test(arguments: 1...5 as ClosedRange<UInt64>)
func inSleepLoungeWalksVerseCalmHush(seed: UInt64) throws {
    var conductor = try loungeConductor(.sleep, seed: seed)
    let starts = conductor.loungeSectionStarts(to: 1300)

    var walk: [String] = []
    for start in starts where start.id != walk.last { walk.append(start.id) }
    #expect(walk == ["verse", "calm", "hush"], "\(starts.map(\.id))")
    let calm = try #require(starts.first { $0.id == "calm" })
    let hush = try #require(starts.first { $0.id == "hush" })
    // A Section is picked when the one before it starts, a 12-bar verse (0.04 of the settle) earlier.
    #expect((1.0 / 3...1.0 / 3 + 0.1).contains(calm.settle), "\(calm.settle)")
    #expect((2.0 / 3...2.0 / 3 + 0.1).contains(hush.settle), "\(hush.settle)")
}

@Test func inFocusLoungePlaysOnlyVerseAndBridgeForAtLeast16Bars() throws {
    var conductor = try loungeConductor(.focus)
    let starts = conductor.loungeSectionStarts(to: 900)

    #expect(starts.allSatisfy { ["verse", "bridge"].contains($0.id) })
    #expect(Set(starts.map(\.id)) == ["verse", "bridge"])
    // 16 bars at 124 BPM.
    for (start, next) in zip(starts, starts.dropFirst()) {
        #expect(next.time - start.time >= 16 * 8 * 60 / 124 - 0.15, "\(start)")
    }
}

/// Remix moves each layer's Amount inside the Purpose's Remix range, keeps the Tempo and the Distances, and Undo
/// brings the Amounts back.
@Test func remixMovesLoungeAmountsInsideThePurposeRange() throws {
    var conductor = try loungeConductor(.focus, seed: 4)
    conductor.userDials["tempo"] = 0.3
    for tick in 0...100 { _ = conductor.advance(to: Double(tick) / 10) }
    let before = conductor.controls

    let undo = conductor.remix()

    for layer in LoungeLayer.allCases.map(\.rawValue) {
        let amount = try #require(conductor.controls[layer]?[.amount])
        #expect((0.30...0.65).contains(amount), "\(layer)")
        #expect(amount != before[layer]?[.amount], "\(layer)")
        #expect(conductor.controls[layer]?[.distance] == before[layer]?[.distance], "\(layer)")
    }
    #expect(conductor.userDials["tempo"] == 0.3)
    conductor.undo(undo)
    #expect(conductor.controls == before)
}

/// Remix as the user's button runs it, through the conductor: a different Section starts, the composer keeps its key,
/// and the patterns change.
@Test(arguments: [1, 2, 3, 4] as [UInt64])
func aRemixThroughTheConductorKeepsTheKeyAndChangesThePatterns(seed: UInt64) throws {
    var conductor = try loungeConductor(.relax, seed: seed)
    for tick in 0...90 { _ = conductor.advance(to: Double(tick) / 10) }
    let composer = { () throws -> LoungeComposer in try #require(conductor.musicState?.composer as? LoungeComposer) }
    let key = try #require(try composer().key)
    let patterns = try composer().patterns
    let section = conductor.section.id

    _ = conductor.remix()
    var sections: [String] = []
    for tick in 91...400 {
        _ = conductor.advance(to: Double(tick) / 10)
        if sections.last != conductor.section.id { sections.append(conductor.section.id) }
    }

    #expect(sections.first { $0 != section } != nil, "\(sections)")
    #expect(try composer().key == key)
    #expect(try composer().patterns != patterns)
}
