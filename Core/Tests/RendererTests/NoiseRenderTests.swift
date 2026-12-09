import AVFoundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// A renderer for a Scene with one noise Element of each color, named by its color, all at level 0.
private func noiseRenderer(rate: Double = outputRate) async throws -> SceneRenderer {
    var scene = testScene()
    scene.elements = NoiseColor.allCases.map { color in
        SceneElement(
            id: color.rawValue, name: color.rawValue, sound: Sound(variants: [], noise: color), timing: .continuous,
            controls: Controls(volume: Control(label: "Volume", initial: 1)))
    }
    let renderer = try SceneRenderer(
        scene: scene, loadClip: { throw RendererError.noClips(element: $0) }, offlineSampleRate: rate)
    try await renderer.startEngine()
    return renderer
}

private let scenes = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "Resources")

/// A renderer for a bundled Scene with only its continuous Elements, and the Scene.
private func bundledRenderer(_ id: String) async throws -> (SceneRenderer, Scene) {
    let audio = scenes.appending(path: "Audio/\(id)")
    var scene = try Scene(file: scenes.appending(path: "Scenes/\(id).json"), audioFolder: audio)
    scene.elements.removeAll { if case .random = $0.timing { true } else { false } }
    let renderer = try SceneRenderer(
        scene: scene, loadClip: { try SceneRenderer.decodeClip(at: audio.appending(path: $0)) },
        offlineSampleRate: outputRate)
    try await renderer.startEngine()
    return (renderer, scene)
}

/// The level that the conductor sends for each Element at its default Volume, with no movement or Dial.
private func defaultLevels(_ scene: Scene) -> [Command] {
    scene.elements.map { element in
        .setLevel(element: element.id, level: element.controls.volume.initial * element.controls.volume.initial * 1.6)
    }
}

/// 20 s of one color alone at `level`, after half a second for the level ramp.
private func render(_ color: NoiseColor, level: Double) async throws -> Output {
    let renderer = try await noiseRenderer()
    await renderer.apply([.setLevel(element: color.rawValue, level: level)])
    var output = Output()
    try await renderer.render(seconds: 20.5, into: &output)
    output.left.removeFirst(output.index(0.5))
    output.right.removeFirst(output.index(0.5))
    return output
}

/// Each test renders seconds to minutes of audio in one synchronous call, which holds a thread of the shared pool. They
/// run one at a time, and never with a real-time test (see `ThreadPoolGate`).
@Suite(.serialized, .heavy)
struct NoiseRenderTests {
    // Spectral density that falls by 10·log10(2)·k dB per octave (k = 0, 1, 2 for white, pink and brown) is S(f) ∝ f^-k.
    // An octave band [f, 2f) then holds power ∝ f^(1 - k), so each band has 10·log10(2)·(1 - k) dB more than the one
    // below: +3 dB for white, 0 dB for pink and -3 dB for brown.
    @Test(arguments: NoiseColor.allCases)
    func eachNoiseColorHasItsSlopeFrom100HzTo6400Hz(color: NoiseColor) async throws {
        let output = try await render(color, level: 1)
        let expected =
            switch color {
            case .white: 10 * log10(2.0)
            case .pink: 0.0
            case .brown: -10 * log10(2.0)
            }

        let bands = octaveBandPowers(output.left, rate: outputRate, from: 100, bands: 6)
        let slopes = zip(bands, bands.dropFirst()).map { 10 * log10($1 / $0) }
        #expect(slopes.allSatisfy { abs($0 - expected) < 1 }, "\(color): \(slopes)")
        // Each channel has its own noise.
        let shared = zip(output.left, output.right).map { Double($0 * $1) }.reduce(0, +) / Double(output.left.count)
        #expect(abs(shared) / (rms(output.left) * rms(output.right)) < 0.1)
    }

    /// Loudness here is BS.1770 integrated loudness without gating (see `LoudnessMeter`), which suits steady beds.
    /// The Forest plays each pair of its wind and stream variants in turn, so its loudness is their power mean.
    @Test(.needsRecordings) func theNoiseSceneAtItsDefaultsIsAsLoudAsTheForestBedsAtTheirs() async throws {
        let (forest, forestScene) = try await bundledRenderer("forest")
        await forest.apply(defaultLevels(forestScene))
        var forestPower = 0.0
        for variant in 0..<3 {
            let time = await forest.time
            await forest.applyAndLoad(
                forestScene.elements.map { crossfade($0.id, to: variant, at: time, over: 0, startPoint: 0) })
            forestPower += try await forest.loudnessPower(seconds: 20, settle: 2) / 3
        }
        let (noise, noiseScene) = try await bundledRenderer("noise")
        await noise.apply(defaultLevels(noiseScene))

        let difference =
            try await LoudnessMeter.lufs(power: noise.loudnessPower(seconds: 20))
            - LoudnessMeter.lufs(power: forestPower)
        #expect(abs(difference) < 0.5, "\(difference) LU")
    }

    @Test func eachNoiseColorAtOneLevelIsAboutAsLoud() async throws {
        var loudness: [Double] = []
        for color in NoiseColor.allCases {
            let renderer = try await noiseRenderer()
            await renderer.apply([.setLevel(element: color.rawValue, level: 1)])
            loudness.append(LoudnessMeter.lufs(power: try await renderer.loudnessPower(seconds: 20)))
        }

        #expect(loudness.max()! - loudness.min()! < 0.5, "\(loudness)")
    }

    /// The K-weighting at 48 kHz has the coefficients that BS.1770 gives.
    @Test func theKWeightingAt48kHzHasTheCoefficientsOfTheStandard() {
        let (shelf, highPass) = KWeighting.coefficients(rate: 48000)
        let standard = [1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585]
        #expect(zip(shelf, standard).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(zip(highPass, [1, -2, 1, -1.99004745483398, 0.99007225036621]).allSatisfy { abs($0 - $1) < 1e-9 })
    }

    /// BS.1770 counts power up to half the sample rate, beyond hearing, so this compares the band from 100 Hz to
    /// 12.8 kHz instead.
    @Test func whiteNoiseKeepsItsLevelInTheHeardBandAt96kHz() async throws {
        var power: [Double] = []
        for rate in [48000.0, 96000] {
            let renderer = try await noiseRenderer(rate: rate)
            await renderer.apply([.setLevel(element: "white", level: 1)])
            let left = try await renderer.renderLeft(seconds: 20)
            power.append(octaveBandPowers(left, rate: rate, from: 100, bands: 7).reduce(0, +))
        }

        #expect(abs(10 * log10(power[1] / power[0])) < 0.5, "\(power)")
    }

    @Test func noiseIsSilentUntilItsLevelRises() async throws {
        let renderer = try await noiseRenderer()
        var output = Output()
        try await renderer.render(seconds: 0.5, into: &output)
        await renderer.apply([.setLevel(element: "pink", level: 1)])
        try await renderer.render(seconds: 0.5, into: &output)

        #expect(output.left(0, 0.5).allSatisfy { $0 == 0 })
        #expect(rms(output.left(0.7, 1)) > 0.005)
    }

    @Test(.tags(.long), arguments: NoiseColor.allCases)
    func tenMinutesOfEachNoiseColorHaveNoRepeat(color: NoiseColor) async throws {
        let renderer = try await noiseRenderer()
        await renderer.apply([.setLevel(element: color.rawValue, level: 1.6)])

        let largest = try await renderer.largestRepeat(seconds: 600)
        #expect(largest < 0.1, "\(color): \(largest)")
    }

    /// The search does find a repeat: a bed loops its clip.
    @Test func theRepeatSearchFindsTheLoopOfABed() async throws {
        let renderer = try await renderer(beds: [
            "wind": [TestClip(seconds: 8, signal: .noise(amplitude: 0.5), channels: 2)]
        ])
        await renderer.applyAndLoad([
            crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0), .setLevel(element: "wind", level: 1),
        ])

        #expect(try await renderer.largestRepeat(seconds: 20) > 0.9)
    }
}

extension Tag {
    /// A test that renders minutes of audio. `swift test` cannot filter by tag, so a quick run skips these by name
    /// (`--skip tenMinutes`, see AGENTS.md). The full run before a push includes them.
    @Tag static var long: Self
}

extension SceneRenderer {
    /// Renders `seconds` after the level ramps have settled and returns the largest correlation of the left channel's
    /// first second with any later second (see `RepeatSearch`). It keeps only the part not searched yet.
    func largestRepeat(seconds: Double) throws -> Double {
        var settle = Output()
        try render(seconds: 0.2, into: &settle)
        let search = RepeatSearch(window: Int(outputRate))
        let block = engine.manualRenderingMaximumFrameCount
        let buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: block)!
        var left = AVAudioFramePosition(seconds * outputRate)
        while left > 0 {
            let frames = AVAudioFrameCount(min(AVAudioFramePosition(block), left))
            let status = try engine.renderOffline(frames, to: buffer)
            precondition(status == .success, "Offline render failed: \(status)")
            search.append(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(frames)))
            left -= AVAudioFramePosition(frames)
        }
        return search.finish()
    }
}
