import Foundation
import Testing

@testable import Common

/// A `UserDefaults` suite of its own, empty, for one test.
private func emptyDefaults(_ suite: String) throws -> UserDefaults {
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

@MainActor
@Test func everyPurposeShowsAllOnFirstUse() throws {
    let defaults = try emptyDefaults("HomeKindsTests.first")
    defer { defaults.removePersistentDomain(forName: "HomeKindsTests.first") }
    let kinds = HomeKinds(defaults: defaults)

    for purpose in Purpose.allCases {
        #expect(kinds.kind(for: purpose) == nil)
    }
}

@MainActor
@Test func aKindSetForFocusReadsBackFromANewStore() throws {
    let defaults = try emptyDefaults("HomeKindsTests.kept")
    defer { defaults.removePersistentDomain(forName: "HomeKindsTests.kept") }
    HomeKinds(defaults: defaults).set(.music, for: .focus)

    #expect(HomeKinds(defaults: defaults).kind(for: .focus) == .music)
    #expect(defaults.string(forKey: "homeKind.focus") == "music")
}

@MainActor
@Test func aKindSetForFocusDoesNotChangeTheOtherPurposes() throws {
    let defaults = try emptyDefaults("HomeKindsTests.other")
    defer { defaults.removePersistentDomain(forName: "HomeKindsTests.other") }
    let kinds = HomeKinds(defaults: defaults)
    kinds.set(.music, for: .focus)

    #expect(kinds.kind(for: .relax) == nil)
    #expect(kinds.kind(for: .sleep) == nil)
    #expect(HomeKinds(defaults: defaults).kind(for: .sleep) == nil)
}

@MainActor
@Test func allRemovesTheKey() throws {
    let defaults = try emptyDefaults("HomeKindsTests.all")
    defer { defaults.removePersistentDomain(forName: "HomeKindsTests.all") }
    let kinds = HomeKinds(defaults: defaults)
    kinds.set(.music, for: .focus)
    kinds.set(nil, for: .focus)

    #expect(kinds.kind(for: .focus) == nil)
    #expect(defaults.object(forKey: "homeKind.focus") == nil)
}

@MainActor
@Test func anUnknownStoredValueReadsAsAll() throws {
    let defaults = try emptyDefaults("HomeKindsTests.unknown")
    defer { defaults.removePersistentDomain(forName: "HomeKindsTests.unknown") }
    defaults.set("jazz", forKey: "homeKind.sleep")

    #expect(HomeKinds(defaults: defaults).kind(for: .sleep) == nil)
}

@Test func theAnnouncementSaysTheKindTheCountAndTheScene() {
    #expect(HomeKinds.announcement(kind: .music, count: 5, scene: "Jam") == "Music, 5 scenes. Jam.")
    #expect(HomeKinds.announcement(kind: nil, count: 13, scene: "Forest") == "All, 13 scenes. Forest.")
    #expect(HomeKinds.announcement(kind: .noise, count: 1, scene: "Noise") == "Noise, 1 scene. Noise.")
}
