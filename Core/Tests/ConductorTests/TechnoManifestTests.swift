import Foundation
import Testing

@testable import Conductor

private let technoFolder = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources/Audio/techno")

/// Decodes the rendered Techno manifest with a scene that has one notes Element of all its notes, with the levels the
/// manifest gives.
@Test func theRenderedTechnoManifestDecodesWithEveryFileInTheFolder() throws {
    let manifest = try Data(contentsOf: technoFolder.appending(path: "manifest.json"))
    let entries = try JSONSerialization.jsonObject(with: manifest) as! [String: [String: Any]]
    #expect(entries.values.allSatisfy { $0["kind"] as? String == "notes" })
    let sources = entries.keys.sorted()
    let scene: [String: Any] = [
        "id": "techno", "title": "Techno", "start": "groove",
        "music": [
            "composer": "techno", "tempo": [112, 142], "tempoDial": "tempo", "stepsPerBeat": 4, "beatsPerBar": 4,
            "swing": 0.12, "distance": ["send": [0.04, 0.64], "cutoff": [18000, 2700]],
        ],
        "dials": ["tempo": ["label": "Tempo", "user": ["label": "Tempo", "value": 0.5]]],
        "sections": ["groove": ["label": "Groove", "bars": 16, "next": ["groove"], "dials": [:]]],
        "elements": [
            [
                "id": "notes", "name": "Notes", "kind": "notes", "vol": 0.5, "sources": sources,
                "levelDb": Dictionary(uniqueKeysWithValues: sources.map { ($0, entries[$0]!["levelDb"]!) }),
                "amount": 0.5, "dist": 0, "labels": ["amount": "Amount", "distance": "Distance"],
            ]
        ],
    ]

    let decoded = try Scene(json: JSONSerialization.data(withJSONObject: scene), manifest: manifest) { file in
        FileManager.default.fileExists(atPath: technoFolder.appending(path: file).path) ? 1 : 0
    }

    let variants = decoded.elements[0].sound.variants
    #expect(variants.count == entries.count)
    #expect(variants.allSatisfy { $0.voice != nil && $0.clips[0].file.hasSuffix(".caf") && $0.clips[0].duration == 1 })
    for voice in ["bass-b0", "acid-b3"] {
        #expect(variants.filter { $0.voice == voice }.allSatisfy { $0.midi != nil }, "\(voice)")
    }
    #expect(Set(variants.filter { $0.voice == "bass-b0" }.compactMap(\.velocity)) == [0.65, 0.95])
    #expect(Set(variants.filter { $0.voice == "acid-b0" }.compactMap(\.velocity)) == [0.6, 1])
}
