import Foundation
import Testing

@testable import Common

@Test func everyGroupStartsExpandedForEveryPurpose() {
    let folds = SceneGroupFolds()
    for purpose in Purpose.allCases {
        #expect(folds.collapsedKinds(in: purpose).isEmpty)
    }
}

@Test func eachPurposeKeepsItsOwnCollapsedGroups() {
    var folds = SceneGroupFolds()
    for kind in SceneKind.allCases where kind != .music {
        folds.toggle(kind, in: .relax)
    }

    #expect(folds.collapsedKinds(in: .relax) == Set(SceneKind.allCases).subtracting([.music]))
    #expect(folds.collapsedKinds(in: .focus).isEmpty)
    #expect(folds.collapsedKinds(in: .sleep).isEmpty)
    folds.toggle(.nature, in: .relax)
    #expect(!folds.isCollapsed(.nature, in: .relax))
}

@Test func expandingTheLastCollapsedGroupLeavesNoEntryForThePurpose() {
    var folds = SceneGroupFolds()
    folds.setCollapsed(true, .urban, in: .focus)
    folds.setCollapsed(false, .urban, in: .focus)

    #expect(folds == SceneGroupFolds())
    #expect(folds.stored.isEmpty)
}

@Test func theFoldsSurviveAStoreRoundTrip() throws {
    var folds = SceneGroupFolds()
    folds.setCollapsed(true, .nature, in: .relax)
    folds.setCollapsed(true, .noise, in: .relax)
    folds.setCollapsed(true, .urban, in: .sleep)
    let defaults = try #require(UserDefaults(suiteName: "SceneGroupFoldsTests"))
    defaults.removePersistentDomain(forName: "SceneGroupFoldsTests")
    defer { defaults.removePersistentDomain(forName: "SceneGroupFoldsTests") }
    defaults.set(folds.stored, forKey: SceneGroupFolds.storageKey)

    let stored = try #require(defaults.dictionary(forKey: SceneGroupFolds.storageKey) as? [String: [String]])
    #expect(SceneGroupFolds(stored: stored) == folds)
    #expect(stored == ["relax": ["nature", "noise"], "sleep": ["urban"]])
}

@Test func aKindOrAPurposeThatTheAppDoesNotKnowIsIgnored() {
    let folds = SceneGroupFolds(stored: ["relax": ["nature", "space"], "dream": ["urban"], "focus": ["space"]])

    #expect(folds.collapsedKinds(in: .relax) == [.nature])
    #expect(folds.stored == ["relax": ["nature"]])
    #expect(folds == SceneGroupFolds(stored: ["relax": ["nature"]]))
}

@Test func aCollapsedGroupShowsOnlyItsHeaderSoTheArrowKeysSkipItsScenes() throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    let groups = catalog.groups(fitting: .relax)
    let open = catalog.rows(fitting: .relax, collapsed: [])
    let folded = catalog.rows(fitting: .relax, collapsed: [.nature])

    #expect(open.count == groups.count + groups.map(\.scenes.count).reduce(0, +))
    #expect(open.first == .header(.nature))
    #expect(folded.first == .header(.nature))
    #expect(folded.dropFirst().first?.kind != .nature)
    #expect(!folded.contains { if case .scene(let scene) = $0 { scene.kind == .nature } else { false } })
    #expect(folded.count == open.count - (groups.first { $0.kind == .nature }?.scenes.count ?? 0))
}

@Test func theListStartsOnItsFirstSceneOrOnItsFirstRowWhenEveryGroupIsCollapsed() throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    let open = catalog.rows(fitting: .relax, collapsed: [])
    let allFolded = catalog.rows(fitting: .relax, collapsed: Set(SceneKind.allCases))
    let natureFolded = catalog.rows(fitting: .relax, collapsed: [.nature])

    #expect(SceneListRow.firstScene(in: open) == 1)
    #expect(SceneListRow.firstScene(in: allFolded) == 0)
    #expect(SceneListRow.firstScene(in: natureFolded) == 2)
}

@Test func aCollapseMovesTheSelectionFromInsideTheGroupToItsHeader() throws {
    let catalog = try SceneCatalog(folder: scenesFolder)
    let open = catalog.rows(fitting: .relax, collapsed: [])
    let folded = catalog.rows(fitting: .relax, collapsed: [.nature])
    let forest = try #require(open.firstIndex { $0.id == "forest" })
    let library = try #require(open.firstIndex { $0.id == "library" })

    #expect(SceneListRow.selection(afterFolding: .nature, from: forest, in: open, to: folded) == 0)
    #expect(
        SceneListRow.selection(afterFolding: .nature, from: library, in: open, to: folded)
            == folded.firstIndex { $0.id == "library" })
    #expect(SceneListRow.selection(afterFolding: .nature, from: 0, in: folded, to: open) == 0)
    #expect(SceneListRow.selection(afterFolding: .nature, from: nil, in: open, to: folded) == nil)
}
