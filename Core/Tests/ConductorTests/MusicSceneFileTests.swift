import Foundation
import TestSupport
import Testing

@testable import Conductor

/// `fields` are extra fields of the keys Element. `controls` gives it the fields of its Amount and Distance controls.
private func fixture(
    music: String? = defaultMusic, kind: String = "notes", tempoUser: Bool = true,
    fields: String = #""tremolo": {"rate": 3.4, "depth": 0.12}"#, controls: Bool = true,
    sources: String = #"["keys"]"#
) -> Data {
    let user = tempoUser ? #", "user": {"label": "Tempo", "value": 0.5}"# : ""
    let controlFields =
        controls ? #""amount": 0.45, "dist": 0.4, "labels": {"amount": "Comping", "distance": "Space"},"# : ""
    let musicField = music.map { #""music": \#($0),"# } ?? ""
    return Data(
        """
        {"id": "lofi", "title": "Lofi", "start": "groove",
         \(musicField)
         "dials": {"tempo": {"label": "Tempo"\(user)}},
         "sections": {"groove": {"label": "Groove", "bars": 16, "energy": 0.6, "next": ["groove"], "dials": {}}},
         "elements": [{"id": "keys", "name": "Keys", "kind": "\(kind)", "vol": 0.7, "voices": 16, \(controlFields)
                       \(fields), "levelDb": {"keys": -20, "pad": -20}, "sources": \(sources)}]}
        """.utf8)
}

private let defaultMusic = music(delay: #"{"steps": 3, "feedback": 0.35, "cutoff": 2200}"#)

private func music(delay: String) -> String {
    """
    {"composer": "lofi", "tempo": [70, 90], "tempoDial": "tempo", "stepsPerBeat": 4, "beatsPerBar": 4,
     "swing": 0.5, "focusMinBars": 24, "delay": \(delay),
     "compressor": {"threshold": -16, "headroom": 5, "attack": 0.01, "release": 0.2}, "busTone": [3800, 9000],
     "distance": {"send": [0.03, 0.53], "cutoff": [18000, 1800]}}
    """
}

private let manifest = Data(
    #"{"keys": {"files": ["keys.caf"], "midi": 60, "voice": "keys"}, "pad": {"files": ["pad.caf"], "loop": true}}"#.utf8
)

private func decode(_ json: Data) throws -> Scene {
    try Scene(json: json, manifest: manifest, clipDuration: { _ in 2 })
}

@Test func aMusicSceneDecodesItsClockSectionsAndComposedElements() throws {
    let scene = try decode(fixture())
    let music = try #require(scene.music)
    #expect(music.composer == "lofi")
    #expect(music.tempo == 70...90)
    #expect(music.tempoDial == "tempo")
    #expect(music.stepsPerBeat == 4)
    #expect(music.beatsPerBar == 4)
    #expect(music.swing == 0.5)
    #expect(music.focusMinBars == 24)
    #expect(music.delay == DelaySetup(steps: 3, feedback: 0.35, cutoff: 2200))
    #expect(music.compressor == CompressorSetup(threshold: -16, headroom: 5, attack: 0.01, release: 0.2))
    #expect(music.busTone == 3800...9000)
    #expect(scene.sections[0].bars == 16)
    #expect(scene.sections[0].energy == 0.6)
    let keys = scene.elements[0]
    guard case .composed = keys.timing else {
        Issue.record("keys is not composed")
        return
    }
    #expect(keys.voices == 16)
    #expect(keys.tremolo == Tremolo(rate: 3.4, depth: 0.12))
    #expect(keys.delaySend == 0)
    #expect(keys.sound.variants[0].midi == 60)
    #expect(keys.sound.variants[0].voice == "keys")
}

@Test func aNotesElementDecodesItsAmountDistanceAndLabels() throws {
    let keys = try decode(fixture()).elements[0]
    #expect(keys.controls.amount?.label == "Comping")
    #expect(keys.controls.amount?.initial == 0.45)
    #expect(keys.controls.distance?.label == "Space")
    #expect(keys.controls.distance?.initial == 0.4)
    #expect(keys.controls.slots == [.volume, .amount, .distance])
    // The music block's Distance: the Space send rises in a straight line, the low-pass falls by the same ratio for
    // each step, and nothing changes the level.
    let distance = try #require(keys.musicDistance)
    #expect(distance == MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800))
    #expect(abs(distance.send(at: 0.5) - 0.28) < 1e-9)
    #expect(abs(distance.cutoff(at: 0.5) - 18000 * pow(0.1, 0.5)) < 1e-6)
}

@Test(arguments: ["dist", "labels"]) func aNotesElementWithoutAControlFieldIsRejected(field: String) {
    let fields = [
        "amount": #""amount": 0.45"#, "dist": #""dist": 0.4"#,
        "labels": #""labels": {"amount": "Comping", "distance": "Space"}"#,
    ]
    let given = fields.filter { $0.key != field }.values.joined(separator: ", ")
    #expect(throws: SceneFileError.missingControl(element: "keys", field: field)) {
        try decode(fixture(fields: given, controls: false))
    }
}

/// Techno's crash and risers: a notes Element that has no row in Tune and no Amount, Distance or labels.
@Test func aNotesElementThatIsNotInTuneNeedsNoAmountDistanceOrLabels() throws {
    let build = try decode(fixture(fields: #""tune": false"#, controls: false)).elements[0]
    #expect(!build.inTune)
    #expect(build.controls.slots == [.volume])
    #expect(try decode(fixture()).elements[0].inTune)
}

@Test func aTuneFieldOnAnElementThatIsNotANotesElementIsRejected() {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.tune")) {
        try decode(fixture(kind: "bed", fields: #""tune": false"#, controls: false))
    }
}

/// Drift Pads has no Amount.
@Test func aNotesElementWithoutAnAmountHasNoAmountControl() throws {
    let fields = #""dist": 0.4, "labels": {"distance": "Space"}"#
    let keys = try decode(fixture(fields: fields, controls: false)).elements[0]
    #expect(keys.controls.amount == nil)
    #expect(keys.controls.slots == [.volume, .distance])
}

/// The prototype sends no vinyl to the reverb at any Distance.
@Test func aNotesElementWithASendKeepsThatSendAtEveryDistance() throws {
    let distance = try #require(try decode(fixture(fields: #""send": 0"#)).elements[0].musicDistance)
    #expect(distance.send(at: 0) == 0 && distance.send(at: 1) == 0)
    #expect(distance.cutoff(at: 1) == 1800)
}

@Test(arguments: [#""send": [0.03, 1.2]"#, #""cutoff": [18000, 0]"#, #""cutoff": [20001, 1800]"#])
func aMusicDistanceOutsideItsRangeIsRejected(field: String) {
    let key = field.hasPrefix(#""send""#) ? #""send": [0.03, 0.53]"# : #""cutoff": [18000, 1800]"#
    #expect(throws: SceneFileError.invalidValue(place: "music.distance")) {
        try decode(fixture(music: defaultMusic.replacingOccurrences(of: key, with: field)))
    }
}

@Test func aMusicSceneWithoutItsDistanceIsRejected() {
    let withoutDistance = defaultMusic.replacingOccurrences(
        of: #",\#n "distance": {"send": [0.03, 0.53], "cutoff": [18000, 1800]}"#, with: "")
    #expect(withoutDistance != defaultMusic)
    #expect(throws: DecodingError.self) { try decode(fixture(music: withoutDistance)) }
}

@Test func theTempoDialMapsLinearlyAcrossTheRange() throws {
    let music = try #require(try decode(fixture()).music)
    #expect(music.bpm(dialValue: 0) == 70)
    #expect(music.bpm(dialValue: 0.5) == 80)
    #expect(music.bpm(dialValue: 1) == 90)
}

@Test func aNotesElementWithoutMusicIsRejected() {
    #expect(throws: SceneFileError.self) { try decode(fixture(music: nil)) }
}

@Test(arguments: ["bed", "noise"]) func aTremoloOnABedOrANoiseIsRejected(kind: String) {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.tremolo")) { try decode(fixture(kind: kind)) }
}

@Test func aBrightSwellOnNotesIsRejected() {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.swell.bright")) {
        try decode(fixture(fields: #""swell": {"label": "Swell", "value": 0.5, "bright": true}"#))
    }
}

/// A swell is bright unless the file says otherwise, so an omitted `bright` is rejected too.
@Test func aSwellOnNotesWithoutBrightIsRejected() {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.swell.bright")) {
        try decode(fixture(fields: #""swell": {"label": "Swell", "value": 0.5}"#))
    }
}

@Test func aDullSwellOnNotesIsAccepted() throws {
    let keys = try decode(fixture(fields: #""swell": {"label": "Swell", "value": 0.5, "bright": false}"#)).elements[0]
    #expect(keys.movement.swell?.bright == false)
}

@Test(arguments: ["bed", "noise"]) func aDelaySendOnABedOrANoiseIsRejected(kind: String) {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.delaySend")) {
        try decode(fixture(kind: kind, fields: #""delaySend": 0.3"#))
    }
}

@Test func aDelaySendOnNotesIsAccepted() throws {
    let keys = try decode(fixture(fields: #""delaySend": 0.3"#)).elements[0]
    #expect(keys.delaySend == 0.3)
    #expect(keys.delaySendFar == nil)
}

/// A pair gives the echo at Distance 0 and at Distance 1, as the Lo-fi melody's Echo (lofi.html:352).
@Test func aDelaySendPairSetsTheEchoAtEachDistance() throws {
    let keys = try decode(fixture(fields: #""delaySend": [0.1, 0.7]"#)).elements[0]
    #expect(keys.delaySend == 0.1)
    #expect(keys.delaySendFar == 0.7)
}

@Test(arguments: [#""delaySend": [0.1]"#, #""delaySend": [0.1, 1.2]"#, #""delaySend": [0.1, 0.7, 0.9]"#])
func aDelaySendPairOutsideItsRangeIsRejected(field: String) {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.delaySend")) {
        try decode(fixture(fields: field))
    }
}

@Test(arguments: ["bed", "noise"]) func aDelaySendPairOnABedOrANoiseIsRejected(kind: String) {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.delaySend")) {
        try decode(fixture(kind: kind, fields: #""delaySend": [0, 0.7]"#))
    }
}

@Test func aDelayFeedbackOfOneIsRejected() {
    #expect(throws: SceneFileError.invalidValue(place: "music.delay")) {
        try decode(fixture(music: music(delay: #"{"steps": 3, "feedback": 1, "cutoff": 2200}"#)))
    }
}

/// At the slowest tempo, 70 BPM with 4 steps per beat, a step lasts 60 / 280 s: 9 steps are 1.93 s, 10 are 2.14 s.
@Test func aDelayLongerThanTwoSecondsAtTheSlowestTempoIsRejected() throws {
    #expect(try decode(fixture(music: music(delay: #"{"steps": 9, "feedback": 0.35, "cutoff": 2200}"#))).music != nil)
    #expect(throws: SceneFileError.invalidValue(place: "music.delay")) {
        try decode(fixture(music: music(delay: #"{"steps": 10, "feedback": 0.35, "cutoff": 2200}"#)))
    }
}

/// The output level is 0 dB unless the Scene sets one, and it cannot raise the bus.
@Test func aMusicSceneDecodesItsOutputLevel() throws {
    func music(outputDb: String) -> String { "{\(outputDb)" + defaultMusic.dropFirst() }
    #expect(try decode(fixture()).music?.outputDb == 0)
    #expect(try decode(fixture(music: music(outputDb: #""outputDb": -7,"#))).music?.outputDb == -7)
    #expect(throws: SceneFileError.invalidValue(place: "music.outputDb")) {
        try decode(fixture(music: music(outputDb: #""outputDb": 1,"#)))
    }
}

@Test func aMusicSceneWithAnUnknownComposerIsRejected() {
    let music = defaultMusic.replacingOccurrences(of: #""composer": "lofi""#, with: #""composer": "jazz""#)
    #expect(throws: SceneFileError.unknownName("jazz", place: "music.composer")) {
        try decode(fixture(music: music))
    }
}

@Test func aMusicSceneWithoutItsTempoDialIsRejected() {
    #expect(throws: SceneFileError.self) { try decode(fixture(tempoUser: false)) }
}

@Test(.needsRecordings) func aSceneWithoutMusicDecodesAsBefore() throws {
    let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
    let json = try Data(contentsOf: repo.appending(path: "Resources/Scenes/forest.json"))
    let manifest = try Data(contentsOf: repo.appending(path: "Resources/Audio/forest/manifest.json"))
    let forest = try Scene(json: json, manifest: manifest, clipDuration: { _ in 1 })
    #expect(forest.music == nil)
    #expect(forest.sections.allSatisfy { $0.bars == nil && $0.energy == nil })
    for element in forest.elements {
        #expect(element.voices == nil && element.tremolo == nil && element.delaySend == 0)
        #expect(element.musicDistance == nil)
        #expect(element.sound.variants.allSatisfy { $0.midi == nil && $0.voice == nil })
        if case .composed = element.timing { Issue.record("\(element.id) is composed") }
    }
}

@Test func aManifestLoopEntryMakesALoopVariant() throws {
    let keys = try decode(fixture(sources: #"["keys", "pad"]"#)).elements[0]
    #expect(keys.sound.variants.map(\.loop) == [false, true])
}

@Test func anElementDistanceBlockOverridesTheScenes() throws {
    let block = #""distance": {"send": [0.1, 0.9], "cutoff": [9000, 900], "dryFarDb": -14}"#
    let keys = try decode(fixture(fields: block)).elements[0]
    #expect(
        keys.musicDistance
            == MusicDistance(sendNear: 0.1, sendFar: 0.9, cutoffNear: 9000, cutoffFar: 900, dryFarDb: -14))
}

@Test func anElementDistanceBlockOutsideItsRangeIsRejected() {
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.distance")) {
        try decode(fixture(fields: #""distance": {"send": [0.1, 1.9], "cutoff": [9000, 900]}"#))
    }
}

@Test func dryFarDbDecodesAndDefaultsToZero() throws {
    #expect(try decode(fixture()).music?.distance.dryFarDb == 0)
    let withDry = defaultMusic.replacingOccurrences(
        of: #""cutoff": [18000, 1800]"#, with: #""cutoff": [18000, 1800], "dryFarDb": -14"#)
    let scene = try decode(fixture(music: withDry))
    #expect(scene.music?.distance.dryFarDb == -14)
    #expect(scene.elements[0].musicDistance?.dryFarDb == -14)
}

@Test func aPositiveDryFarDbIsRejected() {
    let withDry = defaultMusic.replacingOccurrences(
        of: #""cutoff": [18000, 1800]"#, with: #""cutoff": [18000, 1800], "dryFarDb": 3"#)
    #expect(throws: SceneFileError.invalidValue(place: "music.distance")) { try decode(fixture(music: withDry)) }
}

@Test(arguments: ["bed", "events"])
func aDistanceBlockOnANonNotesElementIsRejected(kind: String) {
    let block = #""distance": {"send": [0.1, 0.9], "cutoff": [9000, 900]}"#
    #expect(throws: SceneFileError.invalidValue(place: "elements.keys.distance")) {
        try decode(fixture(kind: kind, fields: block))
    }
}

@Test func anAmountWithoutItsLabelIsRejected() {
    let fields = #""amount": 0.45, "dist": 0.4, "labels": {"distance": "Space"}"#
    #expect(throws: SceneFileError.missingControl(element: "keys", field: "labels")) {
        try decode(fixture(fields: fields, controls: false))
    }
}
