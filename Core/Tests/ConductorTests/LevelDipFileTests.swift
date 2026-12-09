import Foundation
import Testing

@testable import Conductor

/// A Scene with a kick and a bass of `kind`; `dip` is the bass's `dip` block.
private func fixture(kind: String = "notes", dip: String) -> Data {
    Data(
        """
        {"id": "techno", "title": "Techno", "start": "groove",
         "music": {"composer": "lofi", "tempo": [70, 90], "tempoDial": "tempo", "stepsPerBeat": 4, "beatsPerBar": 4,
          "swing": 0.5, "focusMinBars": 24, "delay": {"steps": 3, "feedback": 0.35, "cutoff": 2200},
          "compressor": {"threshold": -16, "headroom": 5, "attack": 0.01, "release": 0.2}, "busTone": [3800, 9000],
          "distance": {"send": [0.03, 0.53], "cutoff": [18000, 1800]}},
         "dials": {"tempo": {"label": "Tempo", "user": {"label": "Tempo", "value": 0.5}}},
         "sections": {"groove": {"label": "Groove", "bars": 16, "energy": 0.6, "next": ["groove"], "dials": {}}},
         "elements": [
          {"id": "kick", "name": "Kick", "kind": "notes", "vol": 0.7, "tune": false, "levelDb": {"kick": -20}, "sources": ["kick"]},
          {"id": "bass", "name": "Bass", "kind": "\(kind)", "vol": 0.7, "tune": false, "levelDb": {"kick": -20}, "dip": \(dip),
           "sources": ["kick"]}]}
        """.utf8)
}

private let goodDip = #"{"by": "kick", "depth": 0.35, "hold": 0.02, "recovery": 0.07}"#

private func decode(_ json: Data) throws -> Scene {
    try Scene(
        json: json, manifest: Data(#"{"kick": {"files": ["kick.caf"], "midi": 36, "voice": "kick"}}"#.utf8),
        clipDuration: { _ in 2 })
}

@Test func aDipDecodesOnANotesElement() throws {
    let scene = try decode(fixture(dip: goodDip))
    #expect(scene.elements[1].dip == LevelDip(source: "kick", depth: 0.35, hold: 0.02, recovery: 0.07))
    #expect(scene.elements[0].dip == nil)
}

@Test func aDipFromAnUnknownElementIsRejected() {
    let dip = goodDip.replacingOccurrences(of: "kick", with: "snare")
    #expect(throws: SceneFileError.unknownName("snare", place: "elements.bass.dip.by")) {
        try decode(fixture(dip: dip))
    }
}

@Test(arguments: ["bed", "noise"]) func aDipOnABedOrANoiseIsRejected(kind: String) {
    #expect(throws: SceneFileError.invalidValue(place: "elements.bass.dip")) {
        try decode(fixture(kind: kind, dip: goodDip))
    }
}

@Test(arguments: [
    #"{"by": "kick", "depth": 1.2, "hold": 0.02, "recovery": 0.07}"#,
    #"{"by": "kick", "depth": 0.35, "hold": 0.02, "recovery": 0}"#,
    #"{"by": "kick", "depth": 0.35, "hold": -0.1, "recovery": 0.07}"#,
])
func aDipWithDepthAboveOneNoRecoveryOrANegativeHoldIsRejected(dip: String) {
    #expect(throws: SceneFileError.invalidValue(place: "elements.bass.dip")) { try decode(fixture(dip: dip)) }
}

@Test func aDipBySourceThatIsABedIsRejected() {
    let json = String(decoding: fixture(dip: goodDip), as: UTF8.self)
        .replacingOccurrences(
            of: #""name": "Kick", "kind": "notes", "vol": 0.7, "tune": false,"#,
            with: #""name": "Kick", "kind": "bed", "vol": 0.7,"#)
    #expect(json.contains(#""kind": "bed""#))
    #expect(throws: SceneFileError.invalidValue(place: "elements.bass.dip.by")) { try decode(Data(json.utf8)) }
}
