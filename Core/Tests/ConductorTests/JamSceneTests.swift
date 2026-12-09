import Foundation
import Testing

@testable import Conductor

private let resources = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

private let leads = ["guitar", "horn"]

/// The bundled Jam with its real manifest. The Conductor tests read no audio, so every clip counts as 1 s long.
private func jam() throws -> Scene {
    try Scene(
        json: Data(contentsOf: resources.appending(path: "Scenes/jam.json")),
        manifest: Data(contentsOf: resources.appending(path: "Audio/jam/manifest.json"))
    ) { _ in 1 }
}

/// What the conductor reports when simmer starts: its note.
private func simmerNote() throws -> String { try #require(try jam().sections.first { $0.id == "simmer" }?.note) }

extension SceneConductor {
    /// Runs every tick up to `seconds` and returns each Section start after the first tick, with its time.
    fileprivate mutating func jamSectionStarts(to seconds: Double) -> [(id: String, time: Double)] {
        var starts: [(id: String, time: Double)] = []
        var bar = musicState?.sectionEndBar
        for tick in 0...Int(seconds * 10) {
            let time = Double(tick) / 10
            _ = advance(to: time)
            if tick == 0 || musicState?.sectionEndBar != bar {
                starts.append((section.id, time))
                bar = musicState?.sectionEndBar
            }
        }
        return starts
    }
}

/// One window that the conductor asked for: its context, the notes and the vamp after it.
private struct JamWindow: Sendable {
    var context: ComposerContext
    var output: ComposerOutput
    var vamp: Int
}

/// Forwards to a `JamComposer` and keeps each window, so that a test can look at what the conductor asks for.
private struct JamRecording: Composer {
    var inner = JamComposer()
    var log: [JamWindow] = []

    mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        let output = inner.compose(context, using: &generator)
        log.append(JamWindow(context: context, output: output, vamp: inner.vampIndex))
        return output
    }

    func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        inner.nextSection(after: section, candidates: candidates, purpose: purpose, settle: settle)
    }

    mutating func remix(using generator: inout some RandomNumberGenerator) { inner.remix(using: &generator) }
}

/// The bundled Jam from the Section `start`, at 100 BPM, with a composer that keeps each window the conductor asks
/// for.
private func jamConductor(start: String, purpose: Purpose, seed: UInt64 = 1) throws -> SceneConductor<SeededGenerator> {
    var scene = try jam()
    scene.start = start
    return SceneConductor(
        scene: scene, startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose,
        composer: JamRecording())
}

extension SceneConductor {
    fileprivate var jamLog: [JamWindow] { (musicState?.composer as? JamRecording)?.log ?? [] }
}

/// The time of the line on which the first Section with this id starts in the log.
private func line(ofFirst id: String, in log: [JamWindow]) throws -> Double {
    let before = try #require(log.last { $0.context.section.id != id && $0.context.nextSection.id == id })
    return before.context.clock.time(ofStep: before.context.sectionEndBar * before.context.clock.stepsPerBar)
}

/// The window that composed the bar: the first that reaches its line. The tempo is steady.
private func window(composing bar: Int, in log: [JamWindow]) -> JamWindow? {
    guard let clock = log.last?.context.clock else { return nil }
    let line = clock.time(ofStep: bar * clock.stepsPerBar)
    return log.first { $0.context.window.upperBound > line }
}

/// The Section that a bar belongs to: bars from the end line on belong to the next Section.
private func section(ofBar bar: Int, in log: [JamWindow]) -> String? {
    window(composing: bar, in: log).map {
        bar >= $0.context.sectionEndBar ? $0.context.nextSection.id : $0.context.section.id
    }
}

/// The bar of the conductor's clock in which a lead note starts: a lead starts at most 17 ms before and 36 ms after
/// its step, and a step is 150 ms.
private func conductorBar(of note: Note, in log: [JamWindow]) -> Int {
    let clock = log.last!.context.clock
    return clock.step(atOrAfter: note.time - 0.07) / clock.stepsPerBar
}

struct JamSceneTests {
    @Test func jamLoadsFromTheBundle() throws {
        let scene = try jam()
        let music = try #require(scene.music)

        #expect(scene.title == "Jam")
        #expect(scene.start == "groove")
        #expect(music.composer == "jam" && Composers.make(id: music.composer) != nil)
        #expect(music.tempo == 92...112 && music.tempoDial == "tempo")
        #expect(music.stepsPerBeat == 4 && music.beatsPerBar == 4 && music.swing == 0.22 && music.focusMinBars == nil)
        #expect(music.delay == DelaySetup(steps: 3, feedback: 0.32, cutoff: 2400))
        #expect(music.compressor == CompressorSetup(threshold: -14, headroom: 8, attack: 0.006, release: 0.2))
        #expect(music.busTone == nil)
        #expect(scene.space.seconds == 1.9 && scene.space.decay == 3.2 && scene.space.wet == 1)

        let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
        for (id, bars, energy, next) in [
            ("groove", 16, 0.5, ["solo", "solo", "trade", "breakdown", "hits", "simmer"]),
            ("solo", 16, 0.52, ["groove", "trade", "hits"]), ("trade", 16, 0.62, ["groove", "hits", "solo"]),
            ("breakdown", 8, 0.32, ["groove", "hits"]), ("hits", 4, 0.82, ["groove"]),
            ("simmer", 16, 0.28, ["groove", "solo"]),
        ] as [(String, Int, Double, [String])] {
            #expect(sections[id]?.bars == bars && sections[id]?.energy == energy, "\(id)")
            #expect(sections[id]?.next == next, "\(id)")
        }
        #expect(scene.allowedSections[.focus] == ["groove", "solo", "trade"])
        #expect(scene.allowedSections[.sleep] == ["groove", "simmer"])
        #expect(scene.elements.allSatisfy { if case .composed = $0.timing { true } else { false } })
        #expect(scene.elements.map(\.id) == JamLayer.allCases.map(\.rawValue))

        let element = { (id: String) in scene.elements.first { $0.id == id }! }
        let voices: [String: Set<String>] = [
            "drums": ["kick", "snare", "rim", "hat", "hat-open", "crash", "tom-0", "tom-1", "tom-2"],
            "bass": ["bass-b0", "bass-b1", "bass-b2", "bass-b3", "bass-dead", "bass-slide"],
            "clav": ["clav", "clav-mute"], "keys": ["keys"],
            "guitar": ["guitar", "guitar-vib", "guitar-bend1", "guitar-bend2"],
            "horn": ["horn", "horn-vib", "horn-fall-30", "horn-fall-55", "horn-fall-85"],
        ]
        for id in voices.keys { #expect(Set(element(id).sound.variants.compactMap(\.voice)) == voices[id], "\(id)") }
        #expect(element("keys").tremolo == Tremolo(rate: 4.3, depth: 0.22))
        #expect(scene.elements.filter { $0.tremolo != nil }.map(\.id) == ["keys"])
        // The guitar's Echo (jam.html:413).
        #expect(element("guitar").delaySend == 0.05 && element("guitar").delaySendFar == 0.45)
        #expect(scene.elements.filter { $0.delaySend > 0 }.map(\.id) == ["guitar"])
        for (id, db) in [("drums", 10.0), ("bass", 6), ("clav", 14), ("keys", 3), ("guitar", 12), ("horn", 12)] {
            #expect(element(id).settleFadeDb == db, "\(id)")
        }
        // Each player's vol, busy, space, amt and dist (jam.html:195-200).
        for (id, volume, amount, distance, amountLabel, distanceLabel) in [
            ("drums", 0.8, 0.5, 0.2, "Busy", "Room"), ("bass", 0.72, 0.5, 0.1, "Moves", "Depth"),
            ("clav", 0.62, 0.5, 0.3, "Chops", "Space"), ("keys", 0.5, 0.4, 0.5, "Swell", "Wash"),
            ("guitar", 0.55, 0.5, 0.35, "Licks", "Echo"), ("horn", 0.55, 0.5, 0.45, "Blow", "Hall"),
        ] {
            let controls = element(id).controls
            #expect(controls.volume.initial == volume, "\(id)")
            #expect(controls.amount?.initial == amount && controls.amount?.label == amountLabel, "\(id)")
            #expect(controls.distance?.initial == distance && controls.distance?.label == distanceLabel, "\(id)")
        }
        // The layer send and low-pass (jam.html:411-412).
        #expect(music.distance == MusicDistance(sendNear: 0.04, sendFar: 0.64, cutoffNear: 18000, cutoffFar: 2700))
        for layer in JamLayer.allCases { #expect(element(layer.rawValue).musicDistance == music.distance, "\(layer)") }
    }

    @Test func theJamTempoDialReads100BPM() throws {
        let scene = try jam()
        let music = try #require(scene.music)
        let tempo = try #require(scene.dials.first { $0.id == "tempo" }?.user)

        #expect(abs(music.bpm(dialValue: tempo.initial) - 100) < 0.01)
        #expect(tempo.words.count == 21 && tempo.words.first == "92 BPM" && tempo.words.last == "112 BPM")
    }

    /// The player's first advance comes a little after the start, and the clock starts one tick after it, so that
    /// bar 0's first step is in the first window: the groove's kick and bass root play on it (jam.html:254, 270).
    @Test(arguments: [0.02, 0.1])
    func jamPlaysTheFirstStepOfBarZero(firstAdvance: Double) throws {
        var conductor = SceneConductor(scene: try jam(), startTime: 0, generator: SeededGenerator(seed: 1))
        var plays = conductor.advance(to: firstAdvance).plays
        let downbeat = try #require(conductor.musicState?.clock.time(ofStep: 0))
        for tick in 1...20 { plays += conductor.advance(to: firstAdvance + Double(tick) / 10).plays }

        #expect(abs(downbeat - (firstAdvance + 0.1)) < 1e-9)
        let onStep = plays.filter { $0.time >= downbeat - 0.01 && $0.time < downbeat + 0.03 }
        #expect(Set(onStep.map(\.element)).isSuperset(of: ["drums", "bass"]), "\(onStep.map(\.element))")
    }

    @Test(arguments: [1, 2, 3] as [UInt64])
    func inFocusJamPlaysOnlyGrooveSoloAndTrade(seed: UInt64) throws {
        var conductor = SceneConductor(
            scene: try jam(), startTime: 0, generator: SeededGenerator(seed: seed), purpose: .focus)
        let starts = conductor.jamSectionStarts(to: 900)

        #expect(starts.allSatisfy { ["groove", "solo", "trade"].contains($0.id) }, "\(starts.map(\.id))")
        #expect(starts.count > 10, "\(starts.count)")
        #expect(Set(starts.map(\.id)).count >= 2, "\(starts.map(\.id))")
    }

    /// Remix moves each player's Amount inside the Purpose's Remix range, keeps the Tempo and the Distances, and Undo
    /// brings the Amounts back.
    @Test func remixMovesJamAmountsInsideThePurposeRange() throws {
        var conductor = SceneConductor(
            scene: try jam(), startTime: 0, generator: SeededGenerator(seed: 4), purpose: .focus)
        conductor.userDials["tempo"] = 0.3
        for tick in 0...100 { _ = conductor.advance(to: Double(tick) / 10) }
        let before = conductor.controls

        let undo = conductor.remix()

        for layer in JamLayer.allCases.map(\.rawValue) {
            let amount = try #require(conductor.controls[layer]?[.amount])
            #expect((0.30...0.65).contains(amount), "\(layer)")
            #expect(amount != before[layer]?[.amount], "\(layer)")
            #expect(conductor.controls[layer]?[.distance] == before[layer]?[.distance], "\(layer)")
        }
        #expect(conductor.userDials["tempo"] == 0.3)
        conductor.undo(undo)
        #expect(conductor.controls == before)
    }

    /// Review Focus 1: Sleep in the middle of a solo or a trade ends it on the first bar line after the composed
    /// notes. Simmer follows, whose parts are drums, bass and keys, so the lead stops there. Each window starts where
    /// the last one ended and holds only its own notes.
    @Test(arguments: ["solo", "trade"], [1, 2, 3] as [UInt64])
    func aPurposeChangeToSleepInASoloEndsTheSoloAtTheNextSection(start: String, seed: UInt64) throws {
        var conductor = try jamConductor(start: start, purpose: .relax, seed: seed)
        _ = conductor.run(to: 14)
        let before = conductor.jamLog.count
        let composed = try #require(conductor.jamLog.last).context
        conductor.purpose = .sleep
        let reports = conductor.run(from: 14.1, to: 60).reports
        let log = conductor.jamLog
        let simmer = try line(ofFirst: "simmer", in: log)
        let notes = log.flatMap(\.output.notes)
        let leadNotes = notes.filter { leads.contains($0.layer) }

        #expect(reports.map(\.line) == [try simmerNote()])
        // From the change on, the Sections follow Sleep's path: simmer follows the solo or trade, then simmer.
        let sleep = log.dropFirst(before).map(\.context)
        #expect(sleep.allSatisfy { [start, "simmer"].contains($0.section.id) && $0.nextSection.id == "simmer" })
        #expect(Set(log.filter { $0.context.section.id == "simmer" }.map(\.context.sectionEndBar)).count == 2)
        // The Section of 16 bars (38.4 s) ends early, on the first bar line at or after the notes composed before the
        // change, which reach 1 s past it.
        let composedUntil = composed.window.upperBound
        #expect(simmer >= composedUntil && simmer < composedUntil + composed.clock.barSeconds, "\(simmer)")
        #expect(leadNotes.contains { $0.time < 14 })
        #expect(leadNotes.allSatisfy { $0.time < simmer }, "\(leadNotes.filter { $0.time >= simmer })")
        #expect(log.filter { $0.context.section.id == "simmer" }.allSatisfy { $0.context.window.lowerBound >= simmer })
        let windows = log.map(\.context.window)
        #expect(zip(windows, windows.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
        #expect(log.allSatisfy { entry in entry.output.notes.allSatisfy { entry.context.window.contains($0.time) } })
        let keys = notes.map { "\($0.layer) \($0.voice) \($0.midi ?? -1) \($0.time)" }
        #expect(Set(keys).count == keys.count)
    }

    /// Review Focus 4 through the conductor, as the user's Remix runs: new Amounts for every player, the composer's
    /// remix, and a different Section from the first bar line after the composed notes. The vamp stays across the
    /// cut, and outside trade and hits at most one lead plays a bar.
    @Test(arguments: ["groove", "solo"], [1, 2, 3, 4] as [UInt64])
    func aRemixThroughTheConductorStartsADifferentSectionOnTheVamp(start: String, seed: UInt64) throws {
        var conductor = try jamConductor(start: start, purpose: .relax, seed: seed)
        _ = conductor.run(to: 9)
        let before = conductor.jamLog
        let last = try #require(before.last)
        let amounts = conductor.controls.mapValues { $0[.amount] }
        _ = conductor.remix()
        #expect(conductor.controls["guitar"]?[.amount] != amounts["guitar"] ?? nil)
        #expect(conductor.controls["horn"]?[.amount] != amounts["horn"] ?? nil)
        _ = conductor.run(from: 9.1, to: 40)
        let log = conductor.jamLog
        let clock = last.context.clock
        let cut = (clock.step(atOrAfter: last.context.window.upperBound) + clock.stepsPerBar - 1) / clock.stepsPerBar
        // The contexts from the Remix up to the conductor's switch.
        let inStart = log.dropFirst(before.count).prefix { $0.context.section.id == start }
        let next = try #require(inStart.first).context.nextSection.id

        #expect(cut < 16, "\(cut)")
        #expect(next != start)
        #expect(inStart.allSatisfy { $0.context.sectionEndBar == cut && $0.context.nextSection.id == next })
        #expect(section(ofBar: cut - 1, in: log) == start && section(ofBar: cut, in: log) == next)
        let line = clock.time(ofStep: cut * clock.stepsPerBar)
        #expect(log.drop { $0.context.section.id != next }.first?.context.window.lowerBound ?? 0 >= line)
        #expect(window(composing: cut - 1, in: log)?.vamp == last.vamp)
        #expect(window(composing: cut, in: log)?.vamp == last.vamp)
        var byBar: [Int: Set<String>] = [:]
        for note in log.flatMap(\.output.notes) where leads.contains(note.layer) {
            byBar[conductorBar(of: note, in: log), default: []].insert(note.layer)
        }
        #expect(byBar.keys.contains { $0 >= cut } || !["groove", "solo", "trade", "hits"].contains(next))
        for (bar, layers) in byBar {
            let id = try #require(section(ofBar: bar, in: log))
            if id != "trade", id != "hits" { #expect(layers.count == 1, "bar \(bar) in \(id): \(layers)") }
        }
    }

    /// Sleep goes to simmer after the first Section and stays there (design ruling on jam.html:582); simmer has no
    /// leads.
    @Test(arguments: [1, 2, 3, 4, 5] as [UInt64])
    func inSleepJamGoesToSimmerAndStays(seed: UInt64) throws {
        var conductor = try jamConductor(start: "groove", purpose: .sleep, seed: seed)
        let reports = conductor.run(to: 160).reports
        let log = conductor.jamLog
        let simmer = try line(ofFirst: "simmer", in: log)

        // The conductor reports a change of Section only.
        #expect(reports.map(\.line) == [try simmerNote()])
        #expect(log.allSatisfy { ["groove", "simmer"].contains($0.context.section.id) })
        #expect(log.allSatisfy { $0.context.nextSection.id == "simmer" })
        #expect(Set(log.filter { $0.context.section.id == "simmer" }.map(\.context.sectionEndBar)).count >= 3)
        #expect(log.flatMap(\.output.notes).allSatisfy { !leads.contains($0.layer) || $0.time < simmer })
    }
}
