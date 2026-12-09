import Foundation
import Testing

@testable import Common

private func streamIDs(_ purpose: Purpose) throws -> [String] {
    ListenStream.scenes(for: purpose, in: try SceneCatalog(folder: scenesFolder).scenes).map(\.id)
}

@Test(arguments: Purpose.allCases)
func theStreamHasEverySceneThatFitsInTheSpecOrderThenTheUnlistedScenesInTheCatalogOrder(_ purpose: Purpose) throws {
    let fitting = try SceneCatalog(folder: scenesFolder).scenes.filter { $0.fit[purpose] == .fits }.map(\.id)
    let listed = ListenStream.order.filter(fitting.contains)
    let unlisted = fitting.filter { !ListenStream.order.contains($0) }

    #expect(try streamIDs(purpose) == listed + unlisted)
}

@Test func theOrderOfThePurposesWrapsBothWays() {
    #expect(ListenStream.purpose(1, after: .relax) == .focus)
    #expect(ListenStream.purpose(1, after: .sleep) == .relax)
    #expect(ListenStream.purpose(-1, after: .relax) == .sleep)
}

@Test func everyBundledSceneHasACaptionLine() throws {
    for scene in try SceneCatalog(folder: scenesFolder).scenes {
        #expect(!scene.line.isEmpty, "\(scene.id)")
        #expect(scene.line.count <= 60, "\(scene.id): the caption shows the line on one or two lines")
    }
}

@MainActor
private func emptyDefaults() -> UserDefaults {
    let name = "ListenStreamTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

@MainActor
@Test func homeOpensOnRelaxWithNoHistoryAndOnTheLatestSessionsPurposeAfterIt() {
    let store = Storage.inMemory()
    let history = PlayHistory(context: store.mainContext)
    #expect(ListenStream.firstPurpose(history: history, defaults: emptyDefaults()) == .relax)

    _ = history.record(scene: "rain", purpose: .focus, kind: .nature, at: Date(timeIntervalSinceReferenceDate: 0))
    _ = history.record(scene: "noise", purpose: .sleep, kind: .noise, at: Date(timeIntervalSinceReferenceDate: 1))
    #expect(ListenStream.firstPurpose(history: history, defaults: emptyDefaults()) == .sleep)
}

#if DEBUG
    @MainActor
    @Test func inADebugBuildTheHomePurposeArgumentPicksTheFirstPurposeWhenItNamesOne() {
        let store = Storage.inMemory()
        let history = PlayHistory(context: store.mainContext)
        let defaults = emptyDefaults()
        defaults.set("sleep", forKey: "homePurpose")
        #expect(ListenStream.firstPurpose(history: history, defaults: defaults) == .sleep)
        defaults.set("dawn", forKey: "homePurpose")
        #expect(ListenStream.firstPurpose(history: history, defaults: defaults) == .relax)
    }
#endif

private func bundledCatalog() throws -> [SceneSummary] {
    try SceneCatalog(folder: scenesFolder).scenes
}

@Test(arguments: Purpose.allCases)
func theKindsOfAPurposeAreTheKindsOfItsStreamInTheOrderOfSceneKind(_ purpose: Purpose) throws {
    let catalog = try bundledCatalog()
    let inStream = Set(ListenStream.scenes(for: purpose, in: catalog).map(\.kind))

    #expect(ListenStream.kinds(for: purpose, in: catalog) == SceneKind.allCases.filter(inStream.contains))
}

@Test func aKindWithNoSceneThatFitsAPurposeIsNotAKindOfThatPurpose() throws {
    let catalog = try bundledCatalog().map { scene in
        var scene = scene
        if scene.kind == .urban { scene.fit[.sleep] = .unfit(reason: "A test with no Urban Scene for Sleep") }
        return scene
    }

    #expect(!ListenStream.kinds(for: .sleep, in: catalog).contains(.urban))
    #expect(ListenStream.kinds(for: .focus, in: catalog).contains(.urban))
}

@Test(arguments: Purpose.allCases, SceneKind.allCases)
func aFilteredStreamHasOnlyItsKindInTheOrderOfTheFullStream(_ purpose: Purpose, _ kind: SceneKind) throws {
    let catalog = try bundledCatalog()
    let full = ListenStream.scenes(for: purpose, in: catalog)

    #expect(
        ListenStream.scenes(for: purpose, kind: kind, in: catalog).map(\.id)
            == full.filter { $0.kind == kind }.map(\.id))
}

@Test(arguments: Purpose.allCases)
func theKindAllGivesTheFullStream(_ purpose: Purpose) throws {
    let catalog = try bundledCatalog()

    #expect(
        ListenStream.scenes(for: purpose, kind: nil, in: catalog).map(\.id)
            == ListenStream.scenes(for: purpose, in: catalog).map(\.id))
}

@Test func aSavedKindShowsOnlyWhileThePurposeHasASceneOfIt() throws {
    let catalog = try bundledCatalog()
    let noUrbanForSleep = catalog.map { scene in
        var scene = scene
        if scene.kind == .urban { scene.fit[.sleep] = .unfit(reason: "A test with no Urban Scene for Sleep") }
        return scene
    }

    #expect(ListenStream.shownKind(.urban, for: .sleep, in: catalog) == .urban)
    #expect(ListenStream.shownKind(.urban, for: .sleep, in: noUrbanForSleep) == nil)
    #expect(ListenStream.shownKind(nil, for: .sleep, in: catalog) == nil)
}

@Test func thePageOfASceneIsItsIndexInTheStreamOrTheFirstPage() throws {
    let stream = ListenStream.scenes(for: .relax, kind: .music, in: try bundledCatalog())
    let last = try #require(stream.last)

    #expect(ListenStream.page(of: last.id, in: stream) == stream.count - 1)
    #expect(ListenStream.page(of: "forest", in: stream) == 0)
    #expect(ListenStream.page(of: nil, in: stream) == 0)
}

@Test(arguments: Purpose.allCases)
func theShownStreamHasTheKindsTheShownKindAndItsScenesInOnePass(_ purpose: Purpose) throws {
    let catalog = try bundledCatalog()
    for saved in [nil] + SceneKind.allCases.map(Optional.some) {
        let shown = ListenStream.shown(for: purpose, saved: saved, in: catalog)
        let kind = ListenStream.shownKind(saved, for: purpose, in: catalog)
        #expect(shown.kinds == ListenStream.kinds(for: purpose, in: catalog))
        #expect(shown.kind == kind)
        #expect(shown.scenes.map(\.id) == ListenStream.scenes(for: purpose, kind: kind, in: catalog).map(\.id))
    }
}
