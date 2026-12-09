import Foundation
import Testing

@testable import Conductor

private let loungeFolder = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources/Audio/lounge")

/// Decodes the rendered Lounge manifest with a scene that has one notes Element of all its notes, with the levels
/// the manifest gives. The composer is "lofi" until the Lounge composer exists.
@Test func theRenderedLoungeManifestDecodesWithEveryFileInTheFolder() throws {
    let manifest = try Data(contentsOf: loungeFolder.appending(path: "manifest.json"))
    let entries = try JSONSerialization.jsonObject(with: manifest) as! [String: [String: Any]]
    #expect(entries.values.allSatisfy { $0["kind"] as? String == "notes" })
    let sources = entries.keys.sorted()
    let scene: [String: Any] = [
        "id": "lounge", "title": "Lounge", "start": "groove",
        "music": [
            "composer": "lofi", "tempo": [110, 140], "tempoDial": "tempo", "stepsPerBeat": 2, "beatsPerBar": 8,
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
        FileManager.default.fileExists(atPath: loungeFolder.appending(path: file).path) ? 1 : 0
    }

    let variants = decoded.elements[0].sound.variants
    #expect(variants.count == entries.count)
    #expect(variants.allSatisfy { $0.voice != nil && $0.clips[0].file.hasSuffix(".caf") })
    for voice in ["guitar", "bass", "vibes"] {
        #expect(variants.filter { $0.voice == voice }.allSatisfy { $0.midi != nil }, "\(voice)")
    }
    #expect(Set(variants.filter { $0.voice == "tap" }.compactMap(\.velocity)) == [0.3, 0.7])
    #expect(variants.first { $0.voice == "kick" }?.velocity == 0.6)
    #expect(variants.first { $0.voice == "rim" }?.velocity == 0.7)
    #expect(variants.filter { $0.voice?.hasPrefix("sweep-") == true }.count == 6)
}
