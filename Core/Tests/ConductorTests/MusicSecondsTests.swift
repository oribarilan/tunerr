import Foundation
import Testing

@testable import Conductor

private let secondsMusic = """
    {"composer": "lofi", "tempo": [60], "stepsPerBeat": 1, "beatsPerBar": 4, "swing": 0,
     "sectionScale": {"focus": 1.6, "sleep": 1.3},
     "distance": {"send": [0.03, 0.53], "cutoff": [18000, 1800]}}
    """

private func secondsFixture(music: String = secondsMusic) -> Data {
    Data(
        """
        {"id": "m", "title": "M", "start": "a", "music": \(music), "sectionLength": [90, 180],
         "dials": {"tone": {"label": "Tone", "user": {"label": "Tone", "value": 0.5}}},
         "sections": {"a": {"label": "A", "next": ["a"], "dials": {}}},
         "elements": [{"id": "keys", "name": "Keys", "kind": "notes", "vol": 0.7, "voices": 4,
                       "amount": 0.5, "dist": 0.4, "labels": {"amount": "A", "distance": "D"}, "levelDb": {"keys": -20},
                       "sources": ["keys"]}]}
        """.utf8)
}

private func decodeSeconds(_ json: Data) throws -> Scene {
    try Scene(
        json: json, manifest: Data(#"{"keys": {"files": ["keys.caf"], "midi": 60, "voice": "keys"}}"#.utf8),
        clipDuration: { _ in 2 })
}

/// `musicScene()` with Sections "a" and "b" in seconds, which list each other, and one tempo with no Dial.
private func secondsScene(length: ClosedRange<Double> = 60...120) -> Scene {
    var scene = musicScene()
    scene.dials = []
    scene.sections = ["a": "b", "b": "a"].sorted { $0.key < $1.key }.map { id, next in
        Section(id: id, label: id.uppercased(), dialTargets: [:], next: [next], energy: 0.5)
    }
    scene.start = "a"
    scene.sectionLength = length
    scene.music?.tempo = 60...60
    scene.music?.tempoDial = nil
    scene.music?.sectionScale = [.focus: 1.6, .sleep: 1.3]
    return scene
}

private func secondsConductor(
    _ scene: Scene, purpose: Purpose, composer: StubComposer? = nil
) -> SceneConductor<SeededGenerator> {
    SceneConductor(
        scene: scene, startTime: 0, generator: SeededGenerator(seed: 7), purpose: purpose, composer: composer)
}

@Test func aMusicSceneWithOneTempoAndNoDialDecodes() throws {
    let music = try #require(decodeSeconds(secondsFixture()).music)
    #expect(music.tempoDial == nil)
    #expect(music.sectionScale == [.focus: 1.6, .sleep: 1.3])
    #expect([0, 0.5, 1].allSatisfy { music.bpm(dialValue: $0) == 60 })
}

@Test func aTempoRangeWithoutATempoDialIsRejected() {
    let range = secondsMusic.replacingOccurrences(of: "[60]", with: "[60, 80]")
    #expect(throws: SceneFileError.invalidValue(place: "music.tempo")) {
        try decodeSeconds(secondsFixture(music: range))
    }
}

@Test func aTempoDialNeedsATempoRange() {
    let dial = secondsMusic.replacingOccurrences(of: #""tempo": [60],"#, with: #""tempo": [60], "tempoDial": "tone","#)
    #expect(throws: SceneFileError.invalidValue(place: "music.tempo")) {
        try decodeSeconds(secondsFixture(music: dial))
    }
}

@Test func aSectionScaleOfAnUnknownPurposeIsRejected() {
    let unknown = secondsMusic.replacingOccurrences(of: #""focus": 1.6"#, with: #""deep": 1.6"#)
    #expect(throws: SceneFileError.unknownName("deep", place: "music.sectionScale")) {
        try decodeSeconds(secondsFixture(music: unknown))
    }
}

@Test func musicSectionsWithoutBarsLastTheirSecondsTimesThePurposeScale() {
    for (purpose, bounds) in [(Purpose.focus, 96.0...192), (.relax, 60...120)] {
        var conductor = secondsConductor(secondsScene(), purpose: purpose)
        let times = [0] + conductor.run(to: 7200).reports.map(\.time)
        let lengths = zip(times, times.dropFirst()).map { $1 - $0 }
        #expect(lengths.count > 30)
        // A Section ends on the first 100 ms tick at or after its end.
        #expect(lengths.allSatisfy { bounds.lowerBound - 0.001...bounds.upperBound + 0.101 ~= $0 })
        #expect(Set(lengths.map { Int($0) }).count > 10)
    }
}

@Test func aMusicSceneHasNoRelaxStartHold() {
    var conductor = secondsConductor(secondsScene(), purpose: .relax)
    let first = conductor.run(to: 300).reports.first?.time
    #expect((first ?? .infinity) <= 120.1)
}

@Test func theComposersPickStillChoosesTheNextSecondsSection() {
    var scene = secondsScene()
    scene.sections.append(Section(id: "c", label: "C", dialTargets: [:], next: ["a"], energy: 0.5))
    scene.sections[0].next = ["b", "c"]
    scene.sections[1].next = ["a", "c"]
    var composer = StubComposer.everyStep
    composer.pick = { _, _ in "b" }
    var conductor = secondsConductor(scene, purpose: .relax, composer: composer)
    let reports = conductor.run(to: 1200).reports
    // "a" lists "c" too, yet the pick "b" wins, and "b" after "b" is no change.
    #expect(reports.map(\.line) == ["Music: b"])
    #expect(conductor.stubContexts.allSatisfy { $0.nextSection.id == "b" })
}

@Test func aRequestedChangeOfASecondsSectionComesOnTheNextTick() throws {
    var conductor = secondsConductor(secondsScene(), purpose: .relax)
    _ = conductor.run(to: 10)
    _ = conductor.remix()
    let reports = conductor.run(from: 10.1, to: 12).reports
    let time = try #require(reports.first?.time)
    #expect(time - 10 <= 0.2)
}

@Test(arguments: [(Purpose.relax, 1.0), (.focus, 1.6), (.sleep, 1.3)])
func theComposerGetsThePurposesSectionScale(purpose: Purpose, scale: Double) {
    var conductor = secondsConductor(secondsScene(), purpose: purpose, composer: .everyStep)
    _ = conductor.run(to: 5)
    #expect(!conductor.stubContexts.isEmpty)
    #expect(conductor.stubContexts.allSatisfy { $0.sectionScale == scale })
}
