import Testing

@testable import Common

@Test(arguments: Purpose.allCases)
func theListGroupsTheScenesThatFitByKindInTheOrderOfTheKinds(_ purpose: Purpose) throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    let fitting = catalog.scenes.filter { $0.fit[purpose] == .fits }
    let groups = catalog.groups(fitting: purpose)

    // A kind with a Scene that fits has one group, and a kind with none has no group.
    #expect(groups.map(\.kind) == SceneKind.allCases.filter { kind in fitting.contains { $0.kind == kind } })
    // Each group lists its kind's Scenes that fit, in the catalog's order. A Scene that does not fit is hidden.
    for group in groups {
        #expect(group.scenes.map(\.id) == fitting.filter { $0.kind == group.kind }.map(\.id), "\(group.kind)")
    }
}

@Test(arguments: Purpose.allCases)
func theHiddenLineNamesEverySceneThatDoesNotFitWithTheReasonOfItsFile(_ purpose: Purpose) throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    let expected = try catalog.scenes.compactMap { scene in
        try unfitReasonInFile(scene.id, purpose).map { "\(scene.title): \($0)" }
    }

    #expect(catalog.unfit(for: purpose).map { "\($0.scene.title): \($0.reason)" } == expected)
}

@Test func whileLibraryIsOpenSleepIsTheOnlyPurposeItDoesNotFit() throws {
    let library = try #require(try SceneCatalog(folder: scenesFolder).scene("library"))

    #expect(library.unfitReason(.sleep) == "Coughs and moving chairs can wake you")
    #expect(library.unfitReason(.relax) == nil)
    #expect(library.unfitReason(.focus) == nil)
}
