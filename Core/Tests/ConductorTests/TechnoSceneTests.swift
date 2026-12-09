import Foundation
import Testing

@testable import Conductor

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// The bundled Techno with its real manifest. The Conductor tests read no audio, so every clip counts as 1 s long.
private func techno() throws -> Scene {
    try Scene(
        json: Data(contentsOf: resources.appending(path: "Scenes/techno.json")),
        manifest: Data(contentsOf: resources.appending(path: "Audio/techno/manifest.json"))
    ) { _ in 1 }
}

private func technoConductor(_ purpose: Purpose, seed: UInt64 = 1) throws -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: try techno(), startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
}

extension SceneConductor {
    /// Runs every tick up to `seconds` and returns each Section start with its time, and every play.
    fileprivate mutating func technoRun(to seconds: Double) -> (
        starts: [(id: String, time: Double)], plays: [EventPlay]
    ) {
        var starts: [(id: String, time: Double)] = []
        var plays: [EventPlay] = []
        var bar = musicState?.sectionEndBar
        for tick in 0...Int(seconds * 10) {
            let time = Double(tick) / 10
            plays += advance(to: time).plays
            if tick == 0 || musicState?.sectionEndBar != bar {
                starts.append((section.id, time))
                bar = musicState?.sectionEndBar
            }
        }
        return (starts, plays)
    }
}

@Test func technoLoadsFromTheBundle() throws {
    let scene = try techno()
    let music = try #require(scene.music)

    #expect(scene.title == "Techno")
    #expect(scene.start == "intro")
    #expect(music.composer == "techno" && Composers.make(id: music.composer) != nil)
    #expect(music.tempo == 112...142 && abs(music.bpm(dialValue: 0.4667) - 126) < 0.01)
    #expect(music.tempoDial == "tempo")
    #expect(music.stepsPerBeat == 4 && music.beatsPerBar == 4 && music.swing == 0.12)
    #expect(music.delay == DelaySetup(steps: 3, feedback: 0.38, cutoff: 2500))
    #expect(
        music.compressor?.threshold == -14 && music.compressor?.attack == 0.005 && music.compressor?.release == 0.15)
    #expect(music.distance == MusicDistance(sendNear: 0.04, sendFar: 0.64, cutoffNear: 18000, cutoffFar: 2700))
    #expect(scene.space.seconds == 2.2 && scene.space.decay == 3.5 && scene.space.wet == 1)

    let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
    for (id, bars, energy, next) in [
        ("intro", 16, 0.3, ["groove"]), ("groove", 16, 0.55, ["lift", "stripped", "lift"]),
        ("stripped", 16, 0.45, ["groove", "lift"]), ("lift", 16, 0.72, ["peak", "breakdown", "peak"]),
        ("peak", 16, 0.95, ["breakdown", "groove", "peak", "stripped"]), ("breakdown", 8, 0.2, ["peak"]),
    ] {
        #expect(sections[id]?.bars == bars && sections[id]?.energy == energy, "\(id)")
        #expect(sections[id]?.next == next, "\(id)")
    }
    #expect(scene.allowedSections[.focus] == ["groove", "stripped"])
    #expect(scene.allowedSections[.sleep] == nil)

    // The composed Elements are the composer's layers and the build, each with the voices the composer asks for.
    #expect(scene.elements.allSatisfy { if case .composed = $0.timing { true } else { false } })
    #expect(scene.elements.map(\.id) == ["kick", "hats", "build", "clap", "perc", "bass", "stab", "acid"])
    let element = { (id: String) in scene.elements.first { $0.id == id }! }
    let voices = { (id: String) in Set(element(id).sound.variants.compactMap(\.voice)) }
    #expect(voices("kick") == ["kick"] && voices("clap") == ["clap-1", "clap-2"])
    #expect(voices("perc") == ["rim", "tom-0", "tom-3", "tom-7"])
    #expect(voices("build") == ["crash", "riser-112", "riser-126", "riser-142"])
    #expect(element("stab").name == "Chords")
    // Each layer's vol, busy and space (148-154).
    for (id, volume, amount, distance) in [
        ("kick", 0.8, 0.2, 0.05), ("hats", 0.5, 0.5, 0.25), ("clap", 0.5, 0.3, 0.45), ("perc", 0.45, 0.4, 0.4),
        ("bass", 0.65, 0.5, 0.1), ("stab", 0.45, 0.4, 0.6), ("acid", 0.4, 0.5, 0.35),
    ] {
        let controls = element(id).controls
        #expect(controls.volume.initial == volume, "\(id)")
        #expect(controls.amount?.initial == amount && controls.amount?.label == "Busy", "\(id)")
        #expect(controls.distance?.initial == distance && controls.distance?.label == "Space", "\(id)")
        #expect(element(id).musicDistance == music.distance, "\(id)")
        #expect(element(id).inTune, "\(id)")
    }
    // The chords feed the dotted-eighth echo (234-236).
    #expect(scene.elements.filter { $0.delaySend > 0 }.map(\.id) == ["stab"])
    #expect(element("stab").delaySend == 0.45 && element("stab").delaySendFar == 0.45)
    // The crash and the risers go to the bus and the Space, with no Amount, no Distance and no row in Tune.
    #expect(!element("build").inTune)
    #expect(element("build").controls.slots == [.volume])
    #expect(element("build").musicDistance?.send(at: 0) == 1)
    #expect(element("build").musicDistance?.cutoff(at: 0) == 18000)
}

/// The prototype's sidechain (`tunerr-techno.html`, line 260): the bass and the chords dip under the kick.
@Test func technosBassAndChordsDipUnderTheKick() throws {
    let scene = try techno()
    let dip = LevelDip(source: "kick", depth: 0.35, hold: 0.02, recovery: 0.07)
    for id in ["bass", "stab"] {
        #expect(scene.elements.first { $0.id == id }?.dip == dip, "\(id)")
    }
    #expect(scene.elements.filter { $0.dip != nil }.count == 2)
}

/// Every voice that `TechnoComposer` names is in the Element of its layer, at every brightness step. A note whose
/// voice is missing would be dropped.
@Test func everyBrightnessVoiceTheComposerPicksIsInTheScene() throws {
    let scene = try techno()
    let voices = { (id: String) in Set(scene.elements.first { $0.id == id }!.sound.variants.compactMap(\.voice)) }
    let steps = ["b0", "b1", "b2", "b3"]

    #expect(voices("bass") == Set(steps.map { "bass-\($0)" }))
    #expect(voices("acid") == Set(steps.map { "acid-\($0)" }))
    #expect(voices("stab") == Set(["am7", "fmaj7", "dm7"].flatMap { chord in steps.map { "stab-\(chord)-\($0)" } }))
    #expect(voices("hats") == Set(steps.map { "hat-open-\($0)" } + (1...4).map { "hat-\($0)" }))
    #expect(["riser-112", "riser-126", "riser-142"].allSatisfy(voices("build").contains))
    // The bass and the acid are pitched: every step has its notes, at two velocities each.
    for id in ["bass", "acid"] {
        let variants = scene.elements.first { $0.id == id }!.sound.variants
        for step in steps {
            let step = variants.filter { $0.voice == "\(id)-\(step)" }
            #expect(!step.isEmpty && step.allSatisfy { $0.midi != nil } && Set(step.compactMap(\.velocity)).count == 2)
        }
    }
}

/// Review Focus 3: in Focus, 30 minutes play only groove and stripped, and no crash and no riser sounds.
@Test(arguments: 1...3 as ClosedRange<UInt64>)
func inFocusTechnoPlaysOnlyGrooveAndStrippedWithNoCrashOrRiser(seed: UInt64) throws {
    var conductor = try technoConductor(.focus, seed: seed)
    let (starts, plays) = conductor.technoRun(to: 1800)

    #expect(starts.allSatisfy { ["groove", "stripped"].contains($0.id) }, "\(starts.map(\.id))")
    #expect(Set(starts.map(\.id)) == ["groove", "stripped"])
    #expect(plays.count > 1000)
    #expect(Set(plays.map(\.element)).isSuperset(of: ["kick", "hats", "bass"]))
    #expect(!plays.contains { $0.element == "build" })
}

/// The same 30 minutes in Relax: the crash and the risers do sound, so the Focus test above checks something.
@Test func inRelaxTechnoTheBuildLayerSounds() throws {
    var conductor = try technoConductor(.relax)
    let plays = conductor.technoRun(to: 1800).plays

    #expect(plays.contains { $0.element == "build" })
}

@Test(arguments: 1...3 as ClosedRange<UInt64>)
func inRelaxTechnoReachesEverySection(seed: UInt64) throws {
    var conductor = try technoConductor(.relax, seed: seed)
    let starts = conductor.technoRun(to: 3600).starts

    #expect(starts.first?.id == "intro")
    #expect(Set(starts.map(\.id)) == ["intro", "groove", "stripped", "lift", "peak", "breakdown"])
}

/// The build Element has no row in Tune, so Remix leaves its Volume, as it leaves a Lofi bed's. The layers move.
@Test(arguments: [Purpose.relax, .focus])
func remixLeavesTechnosCrashAndRisersAndMovesTheLayers(purpose: Purpose) throws {
    for seed in 1...5 as ClosedRange<UInt64> {
        var conductor = try technoConductor(purpose, seed: seed)
        _ = conductor.advance(to: 1)
        let before = conductor.controls

        _ = conductor.remix()

        #expect(conductor.controls["build"] == before["build"], "seed \(seed)")
        for layer in ["kick", "hats", "clap", "perc", "bass", "stab", "acid"] {
            #expect(conductor.controls[layer]?[.volume] != before[layer]?[.volume], "\(layer), seed \(seed)")
            #expect(conductor.controls[layer]?[.amount] != before[layer]?[.amount], "\(layer), seed \(seed)")
            #expect(conductor.controls[layer]?[.distance] == before[layer]?[.distance], "\(layer), seed \(seed)")
        }
    }
}
