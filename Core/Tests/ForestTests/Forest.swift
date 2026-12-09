import AVFoundation

@testable import Conductor
@testable import Renderer

/// The repository root. The tests read the files that the app bundles.
let repo = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let sceneFile = repo.appending(path: "Resources/Scenes/forest.json")
let audioFolder = repo.appending(path: "Resources/Audio/forest")

/// The bundled Forest, loaded as the app loads it.
func forest() throws -> Scene {
    try Scene(file: sceneFile, audioFolder: audioFolder)
}

func forestConductor(
    seed: UInt64 = 1, scene: Scene, purpose: Purpose = .relax
) -> SceneConductor<SeededGenerator> {
    SceneConductor(scene: scene, startTime: 0, generator: SeededGenerator(seed: seed), purpose: purpose)
}

extension Scene {
    func element(_ id: String) -> SceneElement {
        elements.first { $0.id == id }!
    }

    /// The Scene stays in `id` until a test calls `startNextSection()`, which goes to `next`.
    func held(in id: String, then next: String) -> Scene {
        var scene = self
        scene.start = id
        scene.sectionLength = 100_000...100_000
        scene.sections[scene.sections.firstIndex { $0.id == id }!].next = [next]
        return scene
    }
}

extension SceneConductor {
    /// Runs every 100 ms tick from `from` up to `to`, and returns the Commands and each wind gust when it is decided.
    mutating func run(from: Double = 0, to: Double) -> (commands: [Command], gusts: [Gust]) {
        let wind = scene.elements.firstIndex { $0.id == "wind" }!
        var commands: [Command] = []
        var gusts: [Gust] = []
        for tick in Int((from * 10).rounded())...Int((to * 10).rounded()) {
            commands += advance(to: Double(tick) / 10)
            gusts += elementStates[wind].gusts.filter { gust in !gusts.contains { $0.start == gust.start } }
        }
        return (commands, gusts)
    }
}

extension [Command] {
    var plays: [EventPlay] {
        compactMap { if case .play(let play) = $0 { play } else { nil } }
    }

    var reports: [(line: String, time: Double)] {
        compactMap { if case .report(let line, let time) = $0 { (line, time) } else { nil } }
    }

    func plays(of element: String) -> [EventPlay] {
        plays.filter { $0.element == element }
    }
}

/// Each Element's level and bed variant, from the Commands of one tick after another.
struct Mix {
    var levels: [String: Double] = [:]
    var variants: [String: Int] = [:]

    mutating func apply(_ commands: [Command]) {
        for command in commands {
            switch command {
            case .setLevel(let element, let level): levels[element] = level
            case .crossfade(let fade): variants[fade.element] = fade.variant
            default: break
            }
        }
    }

    /// A bed's loudness in dB full scale: its level times the measured level of the variant it plays.
    func bedDb(_ id: String, in scene: Scene) -> Double {
        20 * log10(levels[id] ?? 0) + scene.element(id).sound.variants[variants[id] ?? 0].levelDb
    }

    /// The loudness of the beds together, which add up in power.
    func bedsDb(in scene: Scene) -> Double {
        let beds = scene.elements.filter { if case .continuous = $0.timing { true } else { false } }
        return 10 * log10(beds.map { pow(10, bedDb($0.id, in: scene) / 10) }.reduce(0, +))
    }
}

/// The levels of one audio file at unity gain, in dB full scale, from the mean power of its channels.
struct MeasuredLevel {
    /// Over the whole file.
    var rmsDb: Double
    /// The loudest 125 ms window.
    var peakDb: Double

    init(clip: String) throws {
        let buffer = try SceneRenderer.decodeClip(at: audioFolder.appending(path: clip))
        let count = Int(buffer.frameLength)
        let channels = Int(buffer.format.channelCount)
        var power = [Double](repeating: 0, count: count)
        for channel in 0..<channels {
            let samples = buffer.floatChannelData![channel]
            for frame in 0..<count {
                power[frame] += Double(samples[frame] * samples[frame]) / Double(channels)
            }
        }
        let window = Int(0.125 * buffer.format.sampleRate)
        var sum = 0.0
        var loudest = 0.0
        for frame in 0..<count {
            sum += power[frame]
            if frame >= window { sum -= power[frame - window] }
            if frame >= window - 1 { loudest = max(loudest, sum / Double(window)) }
        }
        rmsDb = 10 * log10(power.reduce(0, +) / Double(count))
        peakDb = 10 * log10(loudest)
    }
}
