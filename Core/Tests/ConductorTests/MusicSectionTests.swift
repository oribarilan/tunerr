import Foundation
import Testing

@testable import Conductor

/// `musicScene()` at 76 BPM (Tempo Dial 0.3), so that bar lines fall between ticks, with Sections "a" of 8 bars,
/// "b" of 16 bars and "c" of 4 bars. "a" starts.
private func sectionScene(next: [String: [String]], focusMinBars: Int? = nil) -> Scene {
    var scene = musicScene()
    scene.dials = [Dial(id: "tempo", label: "Tempo", user: Control(label: "Tempo", initial: 0.3))]
    scene.sections = [("a", 8), ("b", 16), ("c", 4)].map { id, bars in
        Section(
            id: id, label: id.uppercased(), dialTargets: [:], next: next[id] ?? [], bars: bars, energy: 0.5)
    }
    scene.start = "a"
    scene.music?.focusMinBars = focusMinBars
    return scene
}

private func sectionConductor(
    _ scene: Scene, purpose: Purpose = .relax, composer: StubComposer = .everyStep
) -> SceneConductor<SeededGenerator> {
    SceneConductor(
        scene: scene, startTime: 0, generator: SeededGenerator(seed: 1), purpose: purpose, composer: composer)
}

/// The time of the bar line of `bar` in `scene`.
private func barLine(_ bar: Int, in scene: Scene) throws -> Double {
    let music = try #require(scene.music)
    var clock = MusicClock(
        bpm: music.bpm(dialValue: 0.3), stepsPerBeat: music.stepsPerBeat, beatsPerBar: music.beatsPerBar,
        swing: music.swing, startTime: firstBarLine)
    clock.advance(to: firstBarLine + clock.barSeconds * Double(bar - 1))
    return clock.time(ofStep: bar * clock.stepsPerBar)
}

/// The time of the first tick at or after the bar line of `bar` in `scene`.
private func tickAfterBarLine(_ bar: Int, in scene: Scene) throws -> Double {
    (try barLine(bar, in: scene) * 10).rounded(.up) / 10
}

@Test func aSectionOfSixteenBarsEndsOnItsBarLine() throws {
    let scene = sectionScene(next: ["a": ["b"], "b": ["c"], "c": ["a"]])
    var conductor = sectionConductor(scene)
    let reports = conductor.run(to: 80).reports

    #expect(reports.map(\.line) == ["Music: b", "Music: c"])
    #expect(reports.map(\.time) == [try tickAfterBarLine(8, in: scene), try tickAfterBarLine(24, in: scene)])
    let ends = conductor.stubContexts.map { "\($0.section.id) \($0.sectionEndBar)" }
    #expect(Array(Set(ends)).sorted() == ["a 8", "b 24", "c 28"])
}

@Test func focusStretchesSectionsToTheMinimumBars() throws {
    let scene = sectionScene(next: ["a": ["b"], "b": ["c"], "c": ["a"]], focusMinBars: 12)
    var conductor = sectionConductor(scene, purpose: .focus)
    let reports = conductor.run(to: 95).reports

    #expect(reports.map(\.line) == ["Music: b", "Music: c"])
    #expect(reports.map(\.time) == [try tickAfterBarLine(12, in: scene), try tickAfterBarLine(28, in: scene)])
}

@Test func theNextSectionIsKnownWhenASectionStarts() throws {
    // The composer picks "c" after "a" and an unknown Section after "c", which leaves the pick to the conductor.
    var composer = StubComposer.everyStep
    composer.pick = { section, candidates in
        section == "a" && candidates == ["b", "c"] ? "c" : "unknown"
    }
    let scene = sectionScene(next: ["a": ["b", "c"], "b": ["a"], "c": ["a", "b"]])
    var conductor = sectionConductor(scene, composer: composer)
    let reports = conductor.run(to: 45).reports
    let contexts = conductor.stubContexts
    let inA = contexts.filter { $0.section.id == "a" }
    let inC = contexts.filter { $0.section.id == "c" }
    let afterC = try #require(inC.first?.nextSection)

    #expect(!inA.isEmpty && inA.allSatisfy { $0.nextSection.id == "c" })
    #expect(!inC.isEmpty && inC.allSatisfy { $0.nextSection.id == afterC.id })
    #expect(["a", "b"].contains(afterC.id))
    #expect(reports.map(\.line) == ["Music: c", "Music: \(afterC.label.lowercased())"])
    #expect(reports.map(\.time) == [try tickAfterBarLine(8, in: scene), try tickAfterBarLine(12, in: scene)])
}

/// A composer's pick holds when the Purpose allows it, even when the current Section does not list it, as Lofi's
/// Sleep path stays in breakdown although breakdown lists only back and drift.
@Test func theComposersPickHoldsWhenThePurposeAllowsIt() throws {
    var composer = StubComposer.everyStep
    composer.pick = { _, _ in "c" }
    var scene = sectionScene(next: ["a": ["a"], "b": ["a"], "c": ["a"]])
    scene.allowedSections = [.sleep: ["a", "c"]]
    var conductor = sectionConductor(scene, purpose: .sleep, composer: composer)

    #expect(conductor.run(to: 30).reports.map(\.line) == ["Music: c"])

    // A pick that the Purpose does not allow falls back to the Section's list.
    composer.pick = { _, _ in "b" }
    scene.sections[0].next = ["c"]
    var refused = sectionConductor(scene, purpose: .sleep, composer: composer)
    #expect(refused.run(to: 30).reports.map(\.line) == ["Music: c"])
}

@Test func aPurposeChangePicksTheNextSectionAgainAndComposesNothingTwice() throws {
    var scene = sectionScene(next: ["a": ["b", "c"], "b": ["a"], "c": ["a"]])
    scene.allowedSections = [.relax: ["a", "b"], .sleep: ["a", "c"]]
    var conductor = sectionConductor(scene)
    _ = conductor.run(to: 10)
    let before = conductor.stubContexts
    conductor.purpose = .sleep
    let reports = conductor.run(from: 10.1, to: 30).reports
    let contexts = conductor.stubContexts
    let windows = contexts.map(\.window)
    let after = contexts.dropFirst(before.count).filter { $0.section.id == "a" }

    #expect(!before.isEmpty && before.allSatisfy { $0.nextSection.id == "b" })
    #expect(!after.isEmpty && after.allSatisfy { $0.nextSection.id == "c" })
    #expect(zip(windows, windows.dropFirst()).allSatisfy { $0.upperBound == $1.lowerBound })
    #expect(reports.map(\.line) == ["Music: c"])
    #expect(reports.map(\.time) == [try tickAfterBarLine(8, in: scene)])
}

/// The first bar whose line is at or after the end of the composed notes.
private func barAfterComposedNotes(_ conductor: SceneConductor<SeededGenerator>) throws -> Int {
    let state = try #require(conductor.musicState)
    let step = state.clock.step(atOrAfter: state.composedUntil)
    return (step + state.clock.stepsPerBar - 1) / state.clock.stepsPerBar
}

/// At 5.5 s the composed notes reach 6.5 s, past the bar line of bar 2 (6.4 s), so the change waits for bar 3.
@Test func aRemixMidBarSwitchesOnTheFirstBarLineAfterTheComposedNotes() throws {
    var scene = sectionScene(next: ["a": ["b"], "b": ["a"], "c": ["a"]])
    scene.allowedSections = [.relax: ["a", "c"]]
    var conductor = sectionConductor(scene)
    _ = conductor.run(to: 5.5)
    let before = conductor.stubContexts.count
    let end = try barAfterComposedNotes(conductor)
    _ = conductor.remix()
    let reports = conductor.run(from: 5.6, to: 12).reports
    let line = try tickAfterBarLine(end, in: scene)
    let exactLine = try barLine(end, in: scene)
    let asked = conductor.stubContexts.dropFirst(before)

    #expect(end == 3)
    #expect(reports.map(\.line) == ["Music: c"])
    #expect(reports.map(\.time) == [line])
    #expect(
        asked.filter { $0.section.id == "a" }.allSatisfy { $0.sectionEndBar == end && $0.nextSection.id == "c" })
    #expect(asked.filter { $0.section.id == "c" }.allSatisfy { $0.window.lowerBound >= exactLine })
    #expect(asked.contains { $0.section.id == "a" } && asked.contains { $0.section.id == "c" })
}

@Test func aPurposeThatDoesNotAllowTheSectionSwitchesOnTheFirstBarLineAfterTheComposedNotes() throws {
    var scene = sectionScene(next: ["a": ["b"], "b": ["a"], "c": ["a"]])
    scene.allowedSections = [.sleep: ["b", "c"]]
    var conductor = sectionConductor(scene)
    _ = conductor.run(to: 5.5)
    let before = conductor.stubContexts.count
    let end = try barAfterComposedNotes(conductor)
    conductor.purpose = .sleep
    let reports = conductor.run(from: 5.6, to: 12).reports
    let line = try tickAfterBarLine(end, in: scene)
    let exactLine = try barLine(end, in: scene)
    let asked = conductor.stubContexts.dropFirst(before)

    #expect(reports.map(\.line) == ["Music: b"])
    #expect(reports.map(\.time) == [line])
    #expect(
        asked.filter { $0.section.id == "a" }.allSatisfy { $0.sectionEndBar == end && $0.nextSection.id == "b" })
    #expect(asked.filter { $0.section.id == "b" }.allSatisfy { $0.window.lowerBound >= exactLine })
}

@Test func fastForwardSetsTheNextMusicSection() throws {
    var scene = sectionScene(next: ["a": ["b"], "b": ["a"], "c": ["a"]])
    scene.allowedSections = [.relax: ["a", "c"]]
    var conductor = sectionConductor(scene)
    _ = conductor.run(to: 5.5)
    let end = try barAfterComposedNotes(conductor)
    conductor.fastForward = true

    #expect(conductor.musicState?.nextSection?.id == "c")
    #expect(conductor.musicState?.sectionEndBar == end)
    #expect(conductor.run(from: 5.6, to: 12).reports.map(\.time) == [try tickAfterBarLine(end, in: scene)])
}

@Test func aRemixInAMusicSectionWithoutBarsSwitchesOnTheNextTick() {
    var scene = sectionScene(next: ["a": ["b"], "b": ["a"], "c": ["a"]])
    scene.sections = scene.sections.map { section in
        var section = section
        section.bars = nil
        return section
    }
    scene.allowedSections = [.relax: ["a", "c"]]
    var conductor = sectionConductor(scene)
    _ = conductor.run(to: 5.5)
    _ = conductor.remix()

    #expect(conductor.advance(to: 5.6).reports.map(\.line) == ["Music: c"])
}

/// At 24.7 s the composed notes reach 25.7 s, past the end line of "a" (bar 8, 25.4 s): the Remix keeps that line.
@Test func aRemixInTheLastSecondBeforeTheEndLineKeepsTheEndLine() throws {
    var scene = sectionScene(next: ["a": ["b"], "b": ["a"], "c": ["a"]])
    scene.allowedSections = [.relax: ["a", "c"]]
    var conductor = sectionConductor(scene)
    _ = conductor.run(to: 24.7)
    let afterComposedNotes = try barAfterComposedNotes(conductor)
    _ = conductor.remix()

    #expect(afterComposedNotes == 9)
    #expect(conductor.musicState?.sectionEndBar == 8)
    #expect(conductor.musicState?.nextSection?.id == "c")
    let reports = conductor.run(from: 24.8, to: 30).reports
    #expect(reports.map(\.line) == ["Music: c"])
    #expect(reports.map(\.time) == [try tickAfterBarLine(8, in: scene)])
}
