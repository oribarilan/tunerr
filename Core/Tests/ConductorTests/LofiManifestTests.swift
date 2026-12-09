import Foundation
import Testing

@testable import Conductor

private let lofiFolder = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources/Audio/lofi")

/// Decodes the rendered Lofi manifest with a scene that has one notes Element of all its notes and one bed Element
/// for each bed, with the levels the manifest gives.
@Test func theRenderedLofiManifestDecodesWithEveryFileInTheFolder() throws {
    let manifest = try Data(contentsOf: lofiFolder.appending(path: "manifest.json"))
    let entries = try JSONSerialization.jsonObject(with: manifest) as! [String: [String: Any]]
    let notes = entries.filter { $0.value["kind"] as? String == "notes" }
    let beds = entries.filter { $0.value["kind"] as? String == "bed" }
    #expect(notes.count + beds.count == entries.count)
    let element = { (id: String, kind: String, sources: [String]) -> [String: Any] in
        [
            "id": id, "name": id, "kind": kind, "vol": 0.5, "sources": sources,
            "levelDb": Dictionary(uniqueKeysWithValues: sources.map { ($0, entries[$0]!["levelDb"]!) }),
            "amount": 0.5, "dist": 0, "labels": ["amount": "Amount", "distance": "Distance"],
        ]
    }
    let scene: [String: Any] = [
        "id": "lofi", "title": "Lofi", "start": "groove",
        "music": [
            "composer": "lofi", "tempo": [70, 90], "tempoDial": "tempo", "stepsPerBeat": 4, "beatsPerBar": 4,
            "swing": 0.5, "distance": ["send": [0.03, 0.53], "cutoff": [18000, 1800]],
        ],
        "dials": ["tempo": ["label": "Tempo", "user": ["label": "Tempo", "value": 0.5]]],
        "sections": ["groove": ["label": "Groove", "bars": 16, "next": ["groove"], "dials": [:]]],
        "elements": [element("notes", "notes", notes.keys.sorted())]
            + beds.keys.sorted().map { element($0, "bed", [$0]) },
    ]

    let decoded = try Scene(json: JSONSerialization.data(withJSONObject: scene), manifest: manifest) { file in
        FileManager.default.fileExists(atPath: lofiFolder.appending(path: file).path) ? 1 : 0
    }

    let variants = decoded.elements[0].sound.variants
    #expect(variants.count == notes.count)
    #expect(
        Set(variants.compactMap(\.voice)) == [
            "kick", "snare", "snare-ghost", "hat", "hat-open", "pop", "keys", "bass", "melody",
        ])
    #expect(variants.allSatisfy { $0.voice != nil && $0.clips[0].file.hasSuffix(".caf") })
    for voice in ["keys", "bass", "melody"] {
        #expect(variants.filter { $0.voice == voice }.allSatisfy { $0.midi != nil }, "\(voice)")
    }
    #expect(Set(variants.filter { $0.voice == "keys" }.compactMap(\.velocity)) == [0.5, 0.85])
    #expect(variants.first { $0.voice == "snare-ghost" }?.velocity == 0.22)
    #expect(decoded.elements.dropFirst().allSatisfy { $0.sound.variants[0].clips[0].file.hasSuffix(".m4a") })
}
