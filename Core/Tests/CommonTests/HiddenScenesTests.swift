import Foundation
import TestSupport
import Testing

@testable import Common

/// A folder laid out as the app bundle's resources: every bundled Scene file in `Scenes/`, and a `manifest.json` in
/// `Audio/<id>/` for each Scene in `withAudio`.
private func testBundle(withAudio audioIDs: [String]) throws -> Bundle {
    let folder = FileManager.default.temporaryDirectory.appending(path: "hidden-scenes-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: scenesFolder, to: folder.appending(path: "Scenes"))
    for id in audioIDs {
        let audio = folder.appending(path: "Audio/\(id)")
        try FileManager.default.createDirectory(at: audio, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: audio.appending(path: "manifest.json"))
    }
    return try #require(Bundle(url: folder))
}

/// The bundled Scene ids that a build without the recordings shows.
private let playableSceneIDsWithoutRecordings = sceneIDs.filter { !recordedSceneIDs.contains($0) }

private func removeTestBundle(_ bundle: Bundle) {
    try? FileManager.default.removeItem(at: bundle.bundleURL)
}

@Test func aMissingRecordedFolderHidesOnlyThatScene() throws {
    let bundle = try testBundle(withAudio: sceneIDs.filter { $0 != "forest" })
    defer { removeTestBundle(bundle) }

    #expect(try SceneCatalog.bundled(in: bundle).scenes.map(\.id).sorted() == sceneIDs.filter { $0 != "forest" })
}

@Test func withoutTheRecordingsNoiseAndTheMusicScenesStay() throws {
    let bundle = try testBundle(withAudio: sceneIDs.filter { !recordedSceneIDs.contains($0) })
    defer { removeTestBundle(bundle) }
    let scenes = try SceneCatalog.bundled(in: bundle).scenes

    #expect(scenes.map(\.id).sorted() == sceneIDs.filter { !recordedSceneIDs.contains($0) })
    #expect(scenes.filter { $0.kind == .music }.count == 6)
    #expect(scenes.contains { $0.id == "noise" })
}

@Test(arguments: Purpose.allCases)
func withoutTheRecordingsTheMacMenuListsOnlyMusicAndNoise(_ purpose: Purpose) throws {
    let bundle = try testBundle(withAudio: sceneIDs.filter { !recordedSceneIDs.contains($0) })
    defer { removeTestBundle(bundle) }
    let catalog = try SceneCatalog.bundled(in: bundle)
    let listed = catalog.rows(fitting: purpose, collapsed: []).compactMap { row -> String? in
        if case .scene(let scene) = row { scene.id } else { nil }
    }

    #expect(!listed.isEmpty)
    #expect(Set(listed + catalog.unfit(for: purpose).map(\.scene.id)).isDisjoint(with: recordedSceneIDs))
}

@Test func onlyARecordedSceneNeedsItsAudioFolder() throws {
    let bundle = try testBundle(withAudio: [])
    defer { removeTestBundle(bundle) }

    #expect(try SceneCatalog.bundled(in: bundle).scenes.map(\.id).sorted() == playableSceneIDsWithoutRecordings)
}

@Test func theRecordedScenesAreTheNatureAndUrbanScenes() {
    #expect(recordedSceneIDs == ["cafe", "campfire", "forest", "library", "night", "ocean", "rain", "tent", "train"])
}

@Test func aCatalogWithoutAnAudioFolderListsEveryScene() throws {
    #expect(try SceneCatalog(folder: scenesFolder).scenes.map(\.id).sorted() == sceneIDs)
}

@MainActor @Test func aRestoredMixOfAHiddenSceneOpensNoScene() async throws {
    let defaults = try #require(UserDefaults(suiteName: "hidden-\(UUID())"))
    defaults.set("forest", forKey: ScenePlayback.lastSceneKey)
    let playback = ScenePlayback(defaults: defaults) { id in
        Issue.record("The hidden scene \(id) was loaded")
        throw CocoaError(.fileNoSuchFile)
    }
    let bundle = try testBundle(withAudio: sceneIDs.filter { $0 != "forest" })
    defer { removeTestBundle(bundle) }

    await playback.restoreLast(in: try SceneCatalog.bundled(in: bundle))

    #expect(playback.sceneID == nil)
}
