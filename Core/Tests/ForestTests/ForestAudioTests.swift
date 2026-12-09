import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// How far each bird and woodpecker call peaks above the wind and stream together, in dB, in sound: the call's level
/// times its clip's measured peak against each bed's level times its variant's measured level. Distance, which only
/// makes a call quieter, is left out.
private func peaksOverBedsDb(_ purpose: Purpose, seed: UInt64) throws -> [Double] {
    let scene = try forest()
    var clipPeaksDb: [String: Double] = [:]
    for element in scene.elements where element.id == "birds" || element.id == "woodpecker" {
        for clip in element.sound.variants.flatMap(\.clips) {
            clipPeaksDb[clip.file] = try MeasuredLevel(clip: clip.file).peakDb
        }
    }
    var conductor = forestConductor(seed: seed, scene: scene, purpose: purpose)
    var mix = Mix()
    var peaks: [Double] = []
    for tick in 0...36000 {
        let commands = conductor.advance(to: Double(tick) / 10)
        mix.apply(commands)
        for play in commands.plays {
            let file = scene.element(play.element).sound.variants[play.variant].clips[play.clip].file
            let peakDb = 20 * log10(mix.levels[play.element]! * play.level) + clipPeaksDb[file]!
            peaks.append(peakDb - mix.bedsDb(in: scene))
        }
    }
    return peaks
}

@Test(.needsRecordings) func withFocusNoForestCallPeaksMoreThanSixDecibelsAboveTheWindAndStream() throws {
    for seed in UInt64(1)...2 {
        let focus = try peaksOverBedsDb(.focus, seed: seed)
        let relax = try peaksOverBedsDb(.relax, seed: seed)

        #expect(focus.count > 200)
        #expect(focus.max()! <= 6)
        // The cap holds the loudest calls near it, and with Relax the calls peak far higher.
        #expect(focus.max()! > 4.5)
        #expect(relax.max()! > 15)
    }
}

/// The prototype sources are not in git, so the checks against them run only in a checkout that has them.
private let hasPrototypes = FileManager.default.fileExists(atPath: repo.appending(path: "prototypes/forest").path)

@Test(.needsRecordings, .enabled(if: hasPrototypes, "Needs the private prototypes; run scripts/link-private.sh"))
func theAppBundlesEveryClipThatTheManifestLists() throws {
    struct Entry: Decodable { var files: [String] }
    let manifest = try JSONDecoder().decode(
        [String: Entry].self, from: Data(contentsOf: repo.appending(path: "prototypes/forest/assets/manifest.json")))
    let listed = manifest.values.flatMap(\.files)
    let bundled = Set(try FileManager.default.contentsOfDirectory(atPath: audioFolder.path))

    #expect(listed.count == 38)
    for file in listed {
        #expect(bundled.contains(file))
        // Copied as they are.
        let original = try Data(contentsOf: repo.appending(path: "prototypes/forest/assets/\(file)"))
        #expect(try Data(contentsOf: audioFolder.appending(path: file)) == original)
    }
}

@Test(.needsRecordings, .enabled(if: hasPrototypes, "Needs the private prototypes; run scripts/link-private.sh"))
func creditsGiveTheUrlAuthorAndLicenseOfEveryBundledForestFile() throws {
    struct Recording: Decodable {
        var id: String
        var title: String
        var user: String
        var url: String
        var license: String
    }
    let meta = try JSONDecoder().decode(
        [Recording].self, from: Data(contentsOf: repo.appending(path: "prototypes/scenes/forest/raw/meta.json")))
    let credits = try String(contentsOf: repo.appending(path: "CREDITS"), encoding: .utf8)
    let entries = credits.components(separatedBy: "\n\n").map { entry in
        Dictionary(
            entry.split(separator: "\n").compactMap { line in
                line.firstRange(of: ": ").map { (String(line[..<$0.lowerBound]), String(line[$0.upperBound...])) }
            }, uniquingKeysWith: { first, _ in first })
    }
    let files = try FileManager.default.contentsOfDirectory(atPath: audioFolder.path).filter { $0.hasSuffix(".mp3") }

    #expect(files.count == 38)
    for file in files {
        let matches = entries.filter {
            $0["Files"]?.components(separatedBy: ", ").contains("Audio/forest/\(file)") ?? false
        }
        #expect(matches.count == 1, "\(file)")
        let entry = try #require(matches.first)
        let recording = try #require(meta.first { $0.id == String(file.prefix { $0.isNumber }) })
        #expect(entry["Recording"] == recording.title)
        #expect(entry["URL"] == recording.url)
        #expect(entry["Author"] == recording.user)
        #expect(entry["License"]?.hasPrefix("\(recording.license) ") ?? false)
    }
}
