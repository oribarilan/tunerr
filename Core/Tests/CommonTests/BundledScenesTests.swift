import Conductor
import Foundation
import TestSupport
import Testing

@testable import Common

@Test(arguments: playableSceneIDs)
func theBundledSceneDecodesForTheConductorAndTheCatalog(_ id: String) throws {
    let scene = try bundledScene(id)
    let summary = try #require(try SceneCatalog(folder: scenesFolder).scenes.first { $0.id == id })

    #expect(scene.id == id)
    #expect(summary.title == scene.title)
}

@Test func theCatalogListsEverySceneFileInTheOrderOfTheKindsThenByTitle() throws {
    let files = try sceneIDs.map { try sceneFile($0) }
    let rank = { (file: [String: Any]) in
        (
            SceneKind.allCases.map(\.rawValue).firstIndex(of: file["kind"] as? String ?? "") ?? -1,
            file["title"] as? String ?? ""
        )
    }
    let expected = files.sorted { rank($0) < rank($1) }.map { $0["id"] as? String }

    // Nature first, then Urban, then Music, then Noise; each kind by title.
    #expect(try SceneCatalog(folder: scenesFolder).scenes.map(\.id) == expected)
}

@Test(arguments: playableSceneIDs)
func everySourceHasItsBundledClipsAndACredit(_ id: String) throws {
    let scene = try bundledScene(id)
    let credits = try credits().filter { $0.scene == id }
    let folder = repo.appending(path: "Resources/Audio/\(id)")
    // A Scene of synthesized noise has no audio folder.
    let files =
        FileManager.default.fileExists(atPath: folder.path)
        ? try FileManager.default.contentsOfDirectory(atPath: folder.path) : []
    let bundled = Set(files.filter { ["mp3", "caf", "m4a"].contains(URL(filePath: $0).pathExtension) })
    let clips = scene.elements.flatMap(\.sound.variants).flatMap(\.clips).map(\.file)

    // The app bundles the clips that the Scene uses, and no others.
    #expect(Set(clips) == bundled)
    // An Element without a recording is synthesized, and a Scene without clips has no credits.
    for element in scene.elements where element.sound.variants.isEmpty {
        #expect(element.sound.noise != nil, "\(element.id)")
    }
    // A music Scene's clips are rendered from the project's own prototype (`tools/music-render`), not recorded.
    if clips.isEmpty || scene.music != nil {
        #expect(credits.isEmpty)
        return
    }
    for element in scene.elements {
        for variant in element.sound.variants {
            let credit = try #require(
                credits.first { $0.url.absoluteString.hasSuffix("/sounds/\(variant.source)/") }, "\(variant)")
            #expect(!credit.author.isEmpty && !credit.title.isEmpty)
            #expect(["CC0 1.0", "CC BY 3.0", "CC BY 4.0"].contains(credit.license), "\(credit.license)")
            for clip in variant.clips {
                #expect(credit.files.contains("Audio/\(id)/\(clip.file)"), "\(clip.file)")
            }
        }
    }
}

@Test(arguments: sceneIDs)
func theCatalogGivesEachSceneTheKindAndTheFitOfItsFile(_ id: String) throws {
    let summary = try #require(try SceneCatalog(folder: scenesFolder).scene(id))

    #expect(summary.kind.rawValue == (try sceneFile(id)["kind"] as? String))
    for purpose in Purpose.allCases {
        let expected = try unfitReasonInFile(id, purpose).map { Fit.unfit(reason: $0) } ?? .fits
        #expect(summary.fit[purpose] == expected, "\(purpose)")
    }
}

@Test(arguments: playableSceneIDs)
func theSharpMarksOfTheFileReachTheConductorOnEventElementsOnly(_ id: String) throws {
    let scene = try bundledScene(id)
    let elements = try sceneFile(id)["elements"] as? [[String: Any]] ?? []
    let marked = elements.filter { $0["sharp"] as? Bool == true }.compactMap { $0["id"] as? String }

    #expect(Set(scene.elements.filter(\.sharp).map(\.id)) == Set(marked))
    // A sharp Element is a sudden event, so a bed is never sharp.
    for element in scene.elements where element.sharp {
        if case .continuous = element.timing { Issue.record("\(element.id) is a bed") }
    }
}

@Test(arguments: playableSceneIDs)
func anHourOfEachPurposeNamesOnlyElementsVariantsAndClipsTheSceneHas(_ id: String) throws {
    let scene = try bundledScene(id)
    let elements = Dictionary(uniqueKeysWithValues: scene.elements.map { ($0.id, $0) })
    func isBed(_ element: String) -> Bool {
        if case .continuous = elements[element]?.timing { true } else { false }
    }
    func hasVariant(_ element: String, _ variant: Int) -> Bool {
        elements[element]?.sound.variants.indices.contains(variant) ?? false
    }
    for (seed, purpose) in zip(UInt64(1)..., [Purpose.relax, .focus, .sleep]) {
        var conductor = SceneConductor(
            scene: scene, startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
        var played = Set<String>()
        for tick in 0...36000 {
            for command in conductor.advance(to: Double(tick) / 10) {
                switch command {
                case .play(let play):
                    played.insert(play.element)
                    #expect(!isBed(play.element) && hasVariant(play.element, play.variant), "\(play)")
                    let clips = elements[play.element]?.sound.variants[play.variant].clips ?? []
                    #expect(clips.indices.contains(play.clip), "\(play)")
                case .setLevel(let element, _), .setTone(let element, _), .releaseHeld(let element, _),
                    .setNoteGain(let element, _, _), .setHeldDistance(let element, _):
                    #expect(elements[element] != nil, "\(element)")
                case .crossfade(let fade):
                    #expect(isBed(fade.element) && hasVariant(fade.element, fade.variant), "\(fade)")
                case .prepare(let element, let variant, _):
                    #expect(isBed(element) && hasVariant(element, variant), "\(element) \(variant)")
                case .report, .setBusTone, .setDelay, .setWobble:
                    break
                }
            }
        }
        // In an hour of Relax every event Element plays.
        if purpose == .relax {
            let events = scene.elements.filter { !isBed($0.id) }.map(\.id)
            #expect(Set(events) == played, "\(id)")
        }
    }
}
