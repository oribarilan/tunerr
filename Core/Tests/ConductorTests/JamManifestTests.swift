import Foundation
import Testing

@testable import Conductor

private let jamFolder = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources/Audio/jam")

/// Decodes the rendered Jam manifest with a scene that has one notes Element of all its notes, with the levels
/// the manifest gives.
@Test func theRenderedJamManifestDecodesWithEveryFileInTheFolder() throws {
    let manifest = try Data(contentsOf: jamFolder.appending(path: "manifest.json"))
    let entries = try JSONSerialization.jsonObject(with: manifest) as! [String: [String: Any]]
    #expect(entries.values.allSatisfy { $0["kind"] as? String == "notes" })
    let sources = entries.keys.sorted()
    let scene: [String: Any] = [
        "id": "jam", "title": "Jam", "start": "groove",
        "music": [
            "composer": "jam", "tempo": [80, 110], "tempoDial": "tempo", "stepsPerBeat": 2, "beatsPerBar": 8,
            "swing": 0.5, "distance": ["send": [0.03, 0.53], "cutoff": [18000, 1800]],
        ],
        "dials": ["tempo": ["label": "Tempo", "user": ["label": "Tempo", "value": 0.5]]],
        "sections": ["groove": ["label": "Groove", "bars": 4, "next": ["groove"], "dials": [:]]],
        "elements": [
            [
                "id": "notes", "name": "notes", "kind": "notes", "vol": 0.5, "sources": sources,
                "levelDb": Dictionary(uniqueKeysWithValues: sources.map { ($0, entries[$0]!["levelDb"]!) }),
                "amount": 0.5, "dist": 0, "labels": ["amount": "Amount", "distance": "Distance"],
            ]
        ],
    ]

    let decoded = try Scene(json: JSONSerialization.data(withJSONObject: scene), manifest: manifest) { file in
        FileManager.default.fileExists(atPath: jamFolder.appending(path: file).path) ? 1 : 0
    }

    let variants = decoded.elements[0].sound.variants
    #expect(variants.count == entries.count)
    #expect(variants.allSatisfy { $0.voice != nil && $0.clips[0].file.hasSuffix(".caf") })
    let pitched = [
        "bass-b0", "bass-b1", "bass-b2", "bass-b3", "bass-dead", "bass-slide", "clav", "clav-mute", "keys", "guitar",
        "guitar-vib", "guitar-bend1", "guitar-bend2", "horn", "horn-vib", "horn-fall-30", "horn-fall-55",
        "horn-fall-85",
    ]
    for voice in pitched {
        let found = variants.filter { $0.voice == voice }
        #expect(!found.isEmpty && found.allSatisfy { $0.midi != nil }, "\(voice)")
    }
    for voice in ["kick", "snare", "rim", "hat", "hat-open", "crash", "tom-0", "tom-1", "tom-2"] {
        let found = variants.filter { $0.voice == voice }
        #expect(!found.isEmpty && found.allSatisfy { $0.midi == nil }, "\(voice)")
    }
    #expect(Set(variants.filter { $0.voice == "snare" }.compactMap(\.velocity)) == [0.2, 0.9])
    #expect(Set(variants.filter { $0.voice == "hat" }.compactMap(\.velocity)) == [0.3, 0.75])
    #expect(Set(variants.filter { $0.voice == "clav" }.compactMap(\.velocity)) == [0.4, 0.6, 0.8, 1.0])
    #expect(Set(variants.filter { $0.voice == "keys" }.compactMap(\.velocity)) == [0.45, 0.85])
    for voice in ["guitar", "guitar-vib", "guitar-bend1", "horn", "horn-vib", "horn-fall-85"] {
        #expect(Set(variants.filter { $0.voice == voice }.compactMap(\.velocity)) == [0.75], "\(voice)")
    }
}
