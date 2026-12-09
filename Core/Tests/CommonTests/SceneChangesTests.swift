import Conductor
import SwiftData
import TestSupport
import Testing

@testable import Common

/// The defaults of a bundled Scene, as the player starts it.
private func defaults(of scene: Conductor.Scene) -> SceneTuning {
    let conductor = SceneConductor(scene: scene, startTime: 0, generator: SystemRandomNumberGenerator())
    return SceneTuning(defaultsOf: scene, controls: conductor.controls)
}

@Test
func controlPathsReadBackTheirOwnKeys() {
    let paths: [ControlPath] = [
        .control(element: "birds", slot: .volume), .control(element: "wind", slot: .swell),
        .variant(element: "birds", index: 2), .dial("rain"),
    ]
    #expect(paths.map(\.key) == ["element/birds/volume", "element/wind/swell", "element/birds/variant/2", "dial/rain"])
    #expect(paths.map { ControlPath($0.key) } == paths)
    for key in ["birds/volume", "element/birds/loudness", "element/birds/variant/x", "dial", "dial/a/b", ""] {
        #expect(ControlPath(key) == nil, "\(key)")
    }
}

@Test(.needsRecordings)
func changesHoldOnlyTheValuesThatDifferFromTheDefaults() throws {
    let scene = try bundledScene("rain")
    let base = defaults(of: scene)
    let element = try #require(scene.elements.first { !$0.sound.variants.isEmpty && $0.sound.variants.count > 1 })
    let dial = try #require(scene.dials.first { $0.user != nil }?.id)
    var tuning = base
    tuning.controls[element.id]?.set(.volume, to: 0.1)
    tuning.controls[element.id]?.setVariant(0, on: false)
    tuning.userDials[dial] = 0.9

    let changes = SceneChanges(tuning, purpose: .sleep, defaults: base)

    #expect(
        changes.values == [
            "element/\(element.id)/volume": 0.1, "element/\(element.id)/variant/0": 0, "dial/\(dial)": 0.9,
        ])
    #expect(changes.purpose == .sleep)
    #expect(changes.applied(to: base) == tuning)
    #expect(SceneChanges(base, purpose: .relax, defaults: base).values.isEmpty)
}

@Test(.needsRecordings)
func aChangedDefaultReachesAnUntouchedValue() throws {
    var scene = try bundledScene("forest")
    let user = SceneChanges(
        {
            var tuning = defaults(of: scene)
            tuning.controls["birds"]?.set(.volume, to: 0.2)
            return tuning
        }(), purpose: .focus, defaults: defaults(of: scene))

    // An update makes the stream quieter by default.
    let stream = try #require(scene.elements.firstIndex { $0.id == "stream" })
    let oldStream = scene.elements[stream].controls.volume.initial
    scene.elements[stream].controls.volume.initial = oldStream / 2
    let restored = user.applied(to: defaults(of: scene))

    #expect(restored.controls["stream"]?[.volume] == oldStream / 2)
    #expect(restored.controls["birds"]?[.volume] == 0.2)
}

@Test(.needsRecordings)
func aStoredPathForAnElementOrSlotTheSceneNoLongerHasIsIgnored() throws {
    let scene = try bundledScene("forest")
    let base = defaults(of: scene)
    let stream = try #require(base.controls["stream"])
    let missingSlot = try #require(ControlSlot.allCases.first { stream[$0] == nil })
    let changes = SceneChanges(values: [
        "element/owl/volume": 0.3,
        ControlPath.control(element: "stream", slot: missingSlot).key: 0.3,
        "element/birds/variant/9": 0,
        "dial/brightness": 0.3,
        "an old format": 0.3,
        "element/birds/volume": 0.4,
    ])

    let restored = changes.applied(to: base)

    var expected = base
    expected.controls["birds"]?.set(.volume, to: 0.4)
    #expect(restored == expected)
}

@Test(.needsRecordings)
func turningOffVariantsKeepsTheOneThatIsTurnedOn() throws {
    let scene = try bundledScene("forest")
    let base = defaults(of: scene)
    #expect(base.controls["birds"]?.variantsOn == [true, true, true])
    let changes = SceneChanges(values: [
        "element/birds/variant/0": 0, "element/birds/variant/1": 0, "element/birds/variant/2": 0,
    ])

    #expect(changes.applied(to: base).controls["birds"]?.enabledVariants.count == 1)
}

@MainActor
@Test
func theStoreKeepsOneStateForEachScene() throws {
    let container = Storage.inMemory()
    let store = SceneStore(context: container.mainContext)
    #expect(store.changes(of: "forest") == nil)

    try store.save(SceneChanges(values: ["element/birds/volume": 0.2], purpose: .focus), of: "forest")
    try store.save(SceneChanges(values: ["element/birds/volume": 0.3], purpose: .sleep), of: "forest")
    try store.save(SceneChanges(), of: "rain")

    #expect(store.changes(of: "forest") == SceneChanges(values: ["element/birds/volume": 0.3], purpose: .sleep))
    #expect(store.changes(of: "rain") == SceneChanges())
    #expect(try container.mainContext.fetchCount(FetchDescriptor<SceneState>()) == 2)
}

@MainActor
@Test
func mixesAndPlayRecordsAreStored() throws {
    let container = Storage.inMemory()
    let context = container.mainContext
    let mix = NamedMix(name: "Forest 2", sceneID: "forest", changes: SceneChanges(purpose: .sleep))
    context.insert(mix)
    context.insert(PlayRecord(sceneID: "forest", purpose: .sleep, kind: .nature, mixID: mix.id, started: .now))
    try context.save()

    #expect(try context.fetch(FetchDescriptor<NamedMix>()).map(\.changes) == [SceneChanges(purpose: .sleep)])
    let record = try #require(try context.fetch(FetchDescriptor<PlayRecord>()).first)
    #expect(record.mixID == mix.id)
    #expect(record.purpose == "sleep")
}
