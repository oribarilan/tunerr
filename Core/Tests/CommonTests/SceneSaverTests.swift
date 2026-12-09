import Conductor
import TestSupport
import Testing

@testable import Common

private let birdsLow = SceneChanges(values: ["element/birds/volume": 0.2], purpose: .focus)

@MainActor
@Test
func rapidChangesAreSavedOnceTheyStayTheSame() async {
    let container = Storage.inMemory()
    let store = SceneStore(context: container.mainContext)
    let saver = SceneSaver(scene: "forest", store: store, saved: SceneChanges(), quiet: .zero)

    for value in [0.5, 0.4, 0.3, 0.2] {
        saver.schedule(SceneChanges(values: ["element/birds/volume": value], purpose: .focus))
    }
    #expect(store.changes(of: "forest") == nil)
    await saver.timer?.value

    #expect(store.changes(of: "forest") == birdsLow)
}

@MainActor
@Test
func flushSavesThePendingChangesAtOnce() throws {
    let container = Storage.inMemory()
    let store = SceneStore(context: container.mainContext)
    let saver = SceneSaver(scene: "forest", store: store, saved: SceneChanges())

    saver.flush()
    #expect(store.changes(of: "forest") == nil)
    saver.schedule(SceneChanges())
    saver.flush()
    #expect(store.changes(of: "forest") == nil)
    saver.schedule(birdsLow)
    saver.flush()
    #expect(store.changes(of: "forest") == birdsLow)
}

@MainActor
@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func aRestoredForestShowsTheSavedChangesOnItsDefaults() async throws {
    let model = PlayerModel(player: try await forestPlayer())
    let streamVolume = model.controls["stream"]?[.volume]

    await model.restore(birdsLow)

    #expect(model.controls["birds"]?[.volume] == 0.2)
    #expect(model.controls["stream"]?[.volume] == streamVolume)
    #expect(model.purpose == .focus)
    #expect(model.changes == birdsLow)
    model.setControl(.volume, of: "birds", to: 0.3)
    #expect(model.changes.values == ["element/birds/volume": 0.3])
    await model.stop()
}
