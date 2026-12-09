import Conductor
import SwiftData
import Testing

@testable import Common

private let fewBirds = SceneChanges(values: ["element/birds/volume": 0.2], purpose: .relax)

@MainActor
@Test func aSavedMixShowsForItsSceneWithTheSuggestedName() {
    let store = Storage.inMemory()
    let library = MixLibrary(context: store.mainContext)
    let name = library.suggestedName(for: "Forest")
    #expect(name == "Forest 2")
    let mix = library.save(fewBirds, of: "forest", named: name)
    #expect(mix?.name == "Forest 2")
    #expect(library.mixes(of: "forest").map(\.name) == ["Forest 2"])
    #expect(library.mixes(of: "rain").isEmpty)
    #expect(library.suggestedName(for: "Forest") == "Forest 3")
    // A new library on the same store reads the Mix back with its changes.
    #expect(MixLibrary(context: store.mainContext).mix(mix?.id)?.changes == fewBirds)
}

@MainActor
@Test func aRenamedMixKeepsItsChangesAndABlankNameIsIgnored() throws {
    let store = Storage.inMemory()
    let library = MixLibrary(context: store.mainContext)
    let mix = try #require(library.save(fewBirds, of: "forest", named: "Forest 2"))
    library.rename(mix.id, to: "  Forest, few birds ")
    #expect(library.mix(mix.id)?.name == "Forest, few birds")
    library.rename(mix.id, to: "   ")
    #expect(library.mix(mix.id)?.name == "Forest, few birds")
    #expect(library.mix(mix.id)?.changes == fewBirds)
}

@MainActor
@Test func aDeletedMixLeavesTheLibrary() throws {
    let store = Storage.inMemory()
    let library = MixLibrary(context: store.mainContext)
    let mix = try #require(library.save(fewBirds, of: "forest", named: "Forest 2"))
    library.delete(mix.id)
    #expect(library.mixes.isEmpty)
    #expect(library.mix(mix.id) == nil)
}

@MainActor
@Test func aMixOfAHiddenSceneIsNotShown() throws {
    let store = Storage.inMemory()
    let library = MixLibrary(context: store.mainContext)
    library.save(fewBirds, of: "forest", named: "Forest 2")
    library.save(SceneChanges(values: [:], purpose: .focus), of: "lofi", named: "Lo-fi 2")
    let withoutForest = try SceneCatalog(folder: scenesFolder).scenes.filter { $0.id != "forest" }

    #expect(library.mixes(among: withoutForest).map(\.name) == ["Lo-fi 2"])
    #expect(library.mixes.count == 2)
}
