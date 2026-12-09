import Foundation
import Testing

@testable import Conductor

private let noiseFile = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources/Scenes/noise.json")

/// Decodes the Noise file, with one change made to the JSON of each Element. Noise needs no manifest.
private func noiseScene(editingElements edit: (inout [String: Any]) -> Void = { _ in }) throws -> Scene {
    var json = try JSONSerialization.jsonObject(with: Data(contentsOf: noiseFile)) as! [String: Any]
    var elements = json["elements"] as! [[String: Any]]
    for index in elements.indices {
        edit(&elements[index])
    }
    json["elements"] = elements
    return try Scene(json: JSONSerialization.data(withJSONObject: json), manifest: Data("{}".utf8)) { _ in 1 }
}

@Test func theNoiseSceneHasThreeContinuousNoiseElementsWithOnlyAVolume() throws {
    let scene = try noiseScene()

    #expect(scene.elements.map(\.id) == ["white", "pink", "brown"])
    #expect(scene.elements.map(\.name) == ["White noise", "Pink noise", "Brown noise"])
    #expect(scene.elements.map(\.sound.noise) == [.white, .pink, .brown])
    for element in scene.elements {
        #expect(element.sound.variants.isEmpty, "\(element.id)")
        #expect(element.controls.slots == [.volume], "\(element.id)")
        #expect(element.controls.volume.label == "Volume")
        guard case .continuous = element.timing else {
            Issue.record("\(element.id) is not continuous")
            continue
        }
    }
}

@Test func theNoiseDefaultsAreBrown60Pink25AndWhite0() throws {
    let conductor = conductor(scene: try noiseScene())

    #expect(conductor.controls.mapValues { $0[.volume] } == ["white": 0, "pink": 0.25, "brown": 0.6])
}

@Test func theNoiseSceneHasOneSteadySectionWithNoDialsThatEveryPurposeAllows() throws {
    let scene = try noiseScene()

    #expect(scene.sections.map(\.id) == ["steady"])
    #expect(scene.sections[0].label == "Steady")
    #expect(scene.sections[0].dialTargets.isEmpty)
    #expect(scene.dials.isEmpty)
    #expect(scene.start == "steady")
    #expect(scene.allowedSections.isEmpty)
}

@Test func aMalformedNoiseElementFailsWithAClearError() throws {
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.color")) {
        try noiseScene { $0["color"] = "purple" }
    }
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.color")) {
        try noiseScene { $0["color"] = nil }
    }
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.sources")) {
        try noiseScene { $0["sources"] = ["123"] }
    }
    // A noise has no recording levels, no swell and no pitch.
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.levelDb")) {
        try noiseScene { $0["levelDb"] = ["123": -20] }
    }
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.swell")) {
        try noiseScene { $0["swell"] = ["label": "Gusts", "value": 0.5] }
    }
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.pitch")) {
        try noiseScene { $0["pitch"] = 0.04 }
    }
    // A bed names its recordings and has no color.
    #expect(throws: SceneFileError.invalidValue(place: "elements.white.color")) {
        try noiseScene { $0["kind"] = "bed" }
    }
    #expect(throws: SceneFileError.noClips(element: "white", source: nil)) {
        try noiseScene {
            $0["kind"] = "bed"
            $0["color"] = nil
        }
    }
    let error = try #require(throws: SceneFileError.self) { try noiseScene { $0["color"] = "purple" } }
    #expect(error.description == "Missing or invalid value at elements.white.color")
}

@Test(arguments: [Purpose.relax, .focus, .sleep])
func anHourOfNoiseSendsOnlyLevelsThatMoveAroundTheVolumes(purpose: Purpose) throws {
    var conductor = conductor(scene: try noiseScene(), purpose: purpose)
    let commands = conductor.run(to: 3600)

    // No bed rotation, clip event or tone: only levels.
    #expect(commands.allSatisfy { if case .setLevel = $0 { true } else { false } })
    #expect(commands.levels(of: "white").allSatisfy { $0 == 0 })
    let limit = purpose.settings.levelMovementDb
    // With Sleep the Scene settles 8 dB quieter over 20 minutes.
    let settleDb = purpose == .sleep ? Purpose.Settle.fadeDb : 0
    for (id, volume) in [("pink", 0.25), ("brown", 0.6)] {
        let db = commands.levels(of: id).suffix(600).map { 20 * log10($0 / (volume * volume * 1.6)) + settleDb }
        #expect(db.allSatisfy { abs($0) <= limit + 1e-9 }, "\(id)")
        #expect(db.max()! - db.min()! > limit / 4, "\(id) does not move")
    }
}

@Test(arguments: [Purpose.relax, .focus, .sleep])
func remixInNoiseKeepsSteadyAndChangesOnlyTheVolumes(purpose: Purpose) throws {
    var conductor = conductor(scene: try noiseScene(), purpose: purpose)
    _ = conductor.run(to: 10)
    let before = conductor.controls

    let undo = conductor.remix()
    let commands = conductor.run(from: 10.1, to: 20)

    #expect(conductor.section.id == "steady")
    #expect(commands.reports.isEmpty)
    #expect(commands.allSatisfy { if case .setLevel = $0 { true } else { false } })
    for (id, control) in conductor.controls {
        #expect(purpose.settings.remixRange.contains(control[.volume]!), "\(id)")
        #expect(control[.volume] != undo.volumes[id], "\(id)")
        #expect(Array(control.values.keys) == [.volume])
        #expect(control.variantsOn == before[id]?.variantsOn)
    }
    #expect(conductor.userDials.isEmpty)
}

@Test func aNoiseThatPlaysAtRandomTimesIsNotAPlayableScene() throws {
    var scene = try noiseScene()
    scene.elements[1].timing = .random(RandomTiming())

    #expect(throws: SceneFileError.invalidValue(place: "elements.pink.kind")) { try scene.validate() }
}
