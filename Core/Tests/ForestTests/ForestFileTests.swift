import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

@Test(.needsRecordings) func openingTheForestListsItsFourElementsEachWithVariantsAToCOn() throws {
    let scene = try forest()
    let conductor = forestConductor(scene: scene)

    #expect(scene.elements.map(\.name) == ["Wind in trees", "Stream", "Birds", "Woodpecker"])
    for element in scene.elements {
        #expect(element.sound.variants.count == 3)
        #expect(conductor.controls[element.id]?.variantsOn == [true, true, true])
    }
    let gusts = try #require(scene.element("wind").controls.swell)
    #expect(gusts.label == "Gusts" && gusts.initial == 0.5)
    #expect(gusts.words == ["steady", "light", "breezy", "gusty"])
    #expect(scene.dials.map(\.label) == ["Activity", "Wind"])
    #expect(scene.dials.allSatisfy { $0.user == nil })
    let sections = Dictionary(uniqueKeysWithValues: scene.sections.map { ($0.id, $0) })
    #expect(sections["calm"]?.dialTargets == ["wind": 0.3, "activity": 0.5])
    #expect(sections["breezy"]?.dialTargets == ["wind": 0.85, "activity": 0.3])
    #expect(sections["lively"]?.dialTargets == ["wind": 0.25, "activity": 0.9])
    #expect(sections["hush"]?.dialTargets == ["wind": 0.1, "activity": 0.05])
    #expect(sections["hush"]?.next == ["calm"])
    #expect(scene.start == "calm")
    #expect(scene.allowedSections == [.focus: ["calm", "breezy"], .sleep: ["calm", "hush"]])
    #expect(scene.element("birds").movement.spells && scene.element("woodpecker").movement.spells)
    #expect(scene.reactions.count == 2)
}

@Test(.needsRecordings) func theForestStartsWithItsDefaultSettings() throws {
    let scene = try forest()
    let controls = forestConductor(scene: scene).controls
    /// The prototype's Distance slider: 0 is 3 m and 1 is 100 m.
    func metres(_ distance: Double?) -> Double { 3 * pow(100 / 3, distance ?? 0) }
    let perMinute = SceneConductor<SeededGenerator>.eventsPerMinute

    #expect(controls["wind"]?[.volume] == 0.55 && controls["wind"]?[.swell] == 0.5)
    #expect(controls["stream"]?[.volume] == 0.25)
    #expect(controls["birds"]?[.volume] == 0.6)
    #expect((5.5...6.5).contains(perMinute(controls["birds"]?[.amount] ?? 0)))
    #expect((9...11).contains(metres(controls["birds"]?[.distance])))
    #expect(controls["woodpecker"]?[.volume] == 0.5)
    #expect((1.3...1.5).contains(perMinute(controls["woodpecker"]?[.amount] ?? 0)))
    #expect((23...27).contains(metres(controls["woodpecker"]?[.distance])))
    #expect(scene.element("birds").controls.amount?.label == "How often")
}

@Test(.needsRecordings) func theEngineLoadsTheWoodpeckerAsSharpAndTheBirdsNot() throws {
    let scene = try forest()

    #expect(scene.element("woodpecker").sharp)
    #expect(!scene.element("birds").sharp && !scene.element("wind").sharp && !scene.element("stream").sharp)
}

@Test(.needsRecordings) func eachClipDurationIsTheLengthOfItsDecodedAudio() throws {
    let clips = try forest().elements.flatMap(\.sound.variants).flatMap(\.clips)

    #expect(clips.count == 38)
    for clip in clips {
        let audio = try SceneRenderer.decodeClip(at: audioFolder.appending(path: clip.file))
        #expect(abs(clip.duration - Double(audio.frameLength) / audio.format.sampleRate) < 1e-9)
    }
}

@Test(.needsRecordings) func eachVariantLevelInTheForestFileIsTheMeasuredLevelOfItsAudio() throws {
    for element in try forest().elements {
        for variant in element.sound.variants {
            let levels = try variant.clips.map { try MeasuredLevel(clip: $0.file) }
            let measured =
                if case .continuous = element.timing { levels[0].rmsDb } else { levels.map(\.peakDb).max()! }
            // The file rounds to 0.1 dB.
            #expect(abs(variant.levelDb - measured) <= 0.05 + 1e-9, "\(variant.source)")
        }
    }
}

@Test(.needsRecordings) func theEngineReadsThePrototypesTimingPitchAndSendFields() throws {
    let json = try forestFile { json in
        element(2) { birds in
            birds["pitch"] = 0.1
            birds["minGap"] = 8
            birds["answerGap"] = [2, 5]
            birds["regularity"] = 0.9
        }(&json)
        element(0) { $0["send"] = 0.12 }(&json)
    }
    let scene = try decode(json)
    guard case .random(let timing) = scene.element("birds").timing,
        case .random(let woodpecker) = scene.element("woodpecker").timing
    else {
        Issue.record("The birds and the woodpecker play at random")
        return
    }

    #expect(timing.minGap == 8 && timing.answerGap == 2...5 && timing.regularity == 0.9)
    // The prototype's pitch is the width of the spread.
    #expect(abs(scene.element("birds").sound.pitchSpread - 0.05) < 1e-12)
    #expect(scene.element("wind").placement.spaceSend == 0.12)
    // The defaults are the prototype's.
    #expect(woodpecker.minGap == 0.3 && woodpecker.answerGap == 0.6...2 && woodpecker.regularity == 0)
    #expect(scene.element("woodpecker").sound.pitchSpread == 0.03)
    #expect(scene.element("stream").placement.spaceSend == 0)
}

// MARK: - Malformed files

private func decode(_ json: Data) throws -> Scene {
    try Scene(json: json, manifest: Data(contentsOf: audioFolder.appending(path: "manifest.json"))) { _ in 1 }
}

/// The Forest file with one change made to its JSON.
private func forestFile(_ edit: (inout [String: Any]) -> Void) throws -> Data {
    var json = try JSONSerialization.jsonObject(with: Data(contentsOf: sceneFile)) as! [String: Any]
    edit(&json)
    return try JSONSerialization.data(withJSONObject: json)
}

/// Changes one Element of the Forest file's JSON.
private func element(_ index: Int, _ edit: @escaping (inout [String: Any]) -> Void) -> (inout [String: Any]) -> Void {
    { json in
        var elements = json["elements"] as! [[String: Any]]
        edit(&elements[index])
        json["elements"] = elements
    }
}

@Test(.needsRecordings) func aTruncatedForestFileFailsWithADecodingError() throws {
    let json = try Data(contentsOf: sceneFile)

    #expect(throws: DecodingError.self) { try decode(json.prefix(json.count / 2)) }
}

@Test(.needsRecordings) func anElementWithoutAKindFailsWithADecodingErrorThatNamesTheField() throws {
    let json = try forestFile(element(2) { $0["kind"] = nil })

    let error = try #require(throws: DecodingError.self) { try decode(json) }
    guard case .keyNotFound(let key, _) = error else { throw error }
    #expect(key.stringValue == "kind")
}

@Test(.needsRecordings) func aForestFileWithBadDataFailsWithAClearError() throws {
    let cases: [(edit: (inout [String: Any]) -> Void, error: SceneFileError)] = [
        (element(1) { $0["id"] = "wind" }, .duplicateElement(id: "wind")),
        (element(2) { $0["sources"] = [String]() }, .noClips(element: "birds", source: nil)),
        (
            element(2) {
                $0["sources"] = ["123"]
                $0["levelDb"] = ["123": -10]
            }, .noClips(element: "birds", source: "123")
        ),
        // A gust that rises or falls in no time would divide by zero.
        (
            element(0) { wind in
                var swell = wind["swell"] as! [String: Any]
                swell["fall"] = [0, 0]
                wind["swell"] = swell
            }, .invalidValue(place: "elements.wind.swell.fall")
        ),
        (element(2) { $0["vol"] = 1.5 }, .invalidValue(place: "elements.birds.vol")),
        (element(2) { $0["minGap"] = 0 }, .invalidValue(place: "elements.birds.minGap")),
        // More than ±6%.
        (element(2) { $0["pitch"] = 0.13 }, .invalidValue(place: "elements.birds.pitch")),
        (element(2) { $0["pitch"] = -0.01 }, .invalidValue(place: "elements.birds.pitch")),
        (element(2) { $0["regularity"] = 1.5 }, .invalidValue(place: "elements.birds.regularity")),
        (element(2) { $0["answerGap"] = [5, 2] }, .invalidValue(place: "elements.birds.answerGap")),
        (element(0) { $0["send"] = -0.1 }, .invalidValue(place: "elements.wind.send")),
        (element(2) { $0["rate"] = nil }, .missingControl(element: "birds", field: "rate")),
        (element(3) { $0["dist"] = nil }, .missingControl(element: "woodpecker", field: "dist")),
        (element(2) { $0["levelDb"] = [String: Double]() }, .invalidValue(place: "elements.birds.levelDb.811988")),
        ({ $0["start"] = "storm" }, .unknownName("storm", place: "start")),
        (
            { json in
                var sections = json["sections"] as! [String: [String: Any]]
                sections["hush"]?["next"] = ["calm", "storm"]
                json["sections"] = sections
            }, .unknownName("storm", place: "sections.hush.next")
        ),
        (
            { json in
                var reactions = json["reactions"] as! [[String: Any]]
                reactions[0]["target"] = "owl"
                json["reactions"] = reactions
            }, .unknownName("owl", place: "reactions[0]")
        ),
        (
            { json in
                var reactions = json["reactions"] as! [[String: Any]]
                reactions[1]["after"] = [1.8, 0.3]
                json["reactions"] = reactions
            }, .invalidValue(place: "reactions[1].after")
        ),
    ]
    for (edit, expected) in cases {
        let json = try forestFile(edit)
        #expect(throws: expected) { try decode(json) }
    }
    let error = try #require(throws: SceneFileError.self) { try decode(forestFile { $0["start"] = "storm" }) }
    #expect(error.description == "Unknown name \"storm\" in start")
    let noClips = try #require(throws: SceneFileError.self) {
        try decode(
            forestFile(
                element(2) {
                    $0["sources"] = ["123"]
                    $0["levelDb"] = ["123": -10]
                }))
    }
    #expect(noClips.description == "Recording \"123\" of Element \"birds\" has no clips in the manifest")
}
