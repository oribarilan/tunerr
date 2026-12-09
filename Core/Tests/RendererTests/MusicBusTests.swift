import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

/// Lofi's compressor. Headroom 8 dB makes the loud bed lose about 8.7 dB; at 5 dB it loses 10.7 dB.
private let compressor = CompressorSetup(threshold: -16, headroom: 8, attack: 0.01, release: 0.2)

private func music(
    delay: DelaySetup? = nil, compressor: CompressorSetup? = nil, busTone: ClosedRange<Double>? = nil
) -> MusicSetup {
    MusicSetup(
        composer: "lofi", tempo: 70...90, tempoDial: "tempo", stepsPerBeat: 4, beatsPerBar: 4, swing: 0, delay: delay,
        compressor: compressor, busTone: busTone, distance: lofiDistance)
}

@Test func aDelaySendEchoesAfterItsTime() async throws {
    let renderer = try await renderer(
        events: ["keys": TestClip(seconds: 0.0005, signal: .constant(0.5))],
        music: music(delay: DelaySetup(steps: 3, feedback: 0.3, cutoff: 8000)), delaySends: ["keys": 0.5])
    await renderer.apply([.setLevel(element: "keys", level: 1), .setDelay(seconds: 0.5625), event("keys", at: 0.1)])
    var output = Output()
    try await renderer.render(seconds: 1, into: &output)

    func peak(_ from: Double, _ to: Double) -> Double {
        let window = output.left(from, to)
        return Double(window.indices.max { abs(window[$0]) < abs(window[$1]) }!) / outputRate
    }
    let dry = peak(0.05, 0.3)
    let echo = peak(0.4, 0.9)
    #expect(abs(echo - dry - 0.5625) <= 0.005)
}

/// A delay send pair moves the echo with the Distance: 0.1 at Distance 0 and 0.7 at Distance 1, with the dry level
/// kept by the music Distance.
@Test func aDelaySendPairMakesTheEchoLouderWithDistance() async throws {
    func echoOverDry(distance: Double) async throws -> Double {
        let renderer = try await renderer(
            events: ["keys": TestClip(seconds: 0.1, signal: .sine(frequency: 200, amplitude: 0.3))], composed: ["keys"],
            music: music(delay: DelaySetup(steps: 3, feedback: 0.3, cutoff: 8000)), delaySends: ["keys": 0.1],
            delaySendFars: ["keys": 0.7], musicDistances: ["keys": lofiDistance])
        await renderer.apply([
            .setLevel(element: "keys", level: 1), .setDelay(seconds: 0.5625),
            event("keys", at: 0.1, distance: distance),
        ])
        var output = Output()
        try await renderer.render(seconds: 1, into: &output)
        // The tone sounds from 0.1 s to 0.2 s and its first echo 0.5625 s later.
        return rms(output.left(0.68, 0.74)) / rms(output.left(0.12, 0.18))
    }
    let near = try await echoOverDry(distance: 0)
    let far = try await echoOverDry(distance: 1)
    #expect(near > 0.05 && near < 0.15)
    #expect(abs(far / near - 7) < 0.7)
}

@Test func theBusToneDullsTheMix() async throws {
    func energyAbove8kHz(cutoff: Double) async throws -> Double {
        let renderer = try await renderer(
            events: ["hiss": TestClip(seconds: 5, signal: .noise(amplitude: 0.3))], music: music(busTone: 3800...18000))
        await renderer.apply([
            .setLevel(element: "hiss", level: 1), .setBusTone(cutoff: cutoff, time: 0), event("hiss", at: 0.1),
        ])
        var output = Output()
        try await renderer.render(seconds: 4.5, into: &output)
        // After the tone's glide.
        return octaveBandPowers(Array(output.left(2.5, 4.5)), rate: outputRate, from: 8000, bands: 2).reduce(0, +)
    }
    let bright = try await energyAbove8kHz(cutoff: 18000)
    let dull = try await energyAbove8kHz(cutoff: 3800)
    #expect(10 * log10(bright / dull) >= 12)
}

/// The tone holds until the bar line it belongs to and glides to the new cutoff over 2 s from there, as the
/// prototype's glide with its 0.8 s time constant (lofi.html:553) mostly does.
@Test func theBusToneGlidesFromItsBarLine() async throws {
    let renderer = try await renderer(music: music(busTone: 3800...9000))
    await renderer.apply([.setBusTone(cutoff: 3800, time: 1)])
    var output = Output()
    var cutoffs: [Double: Float] = [:]
    for tick in 1...35 {
        try await renderer.render(seconds: 0.1, into: &output)
        cutoffs[Double(tick) / 10] = await renderer.busCutoff
    }

    #expect(cutoffs[0.5] == 9000 && cutoffs[1.0] == 9000)
    #expect(cutoffs[2.0]! < 9000 && cutoffs[2.0]! > 3800)
    #expect(cutoffs[3.1] == 3800 && cutoffs[3.5] == 3800)
}

@Test func theCompressorSitsAfterTheToneAndLowersALoudBed() async throws {
    let loud = try await compressorLevels(music: music(compressor: compressor), overThreshold: 12)
    #expect(abs(loud.input - (compressor.threshold + 12)) < 0.5)
    #expect((4...10).contains(loud.input - loud.output))
    let quiet = try await compressorLevels(music: music(compressor: compressor), overThreshold: -6)
    #expect(abs(quiet.input - (compressor.threshold - 6)) < 0.5)
    #expect(abs(quiet.input - quiet.output) < 0.5)

    let graph = try await renderer(music: music(compressor: compressor))
    #expect(await graph.toneFeedsCompressor)
    #expect(await graph.compressorFeedsTheOutputLevelIntoMaster)
}

@Test(.needsRecordings) func aSceneWithoutMusicHasTheSameGraphAsBefore() async throws {
    let resources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Resources")
    let audio = resources.appending(path: "Audio/forest")
    var forest = try Scene(file: resources.appending(path: "Scenes/forest.json"), audioFolder: audio)
    func nodeCount() async throws -> Int {
        try await SceneRenderer(
            scene: forest, loadClip: { try SceneRenderer.decodeClip(at: audio.appending(path: $0)) },
            offlineSampleRate: outputRate
        ).nodeCount
    }
    let before = try await nodeCount()
    // The count before the music bus was added.
    #expect(before == 63)
    forest.music = music(delay: DelaySetup(steps: 3, feedback: 0.3, cutoff: 2200), compressor: compressor)
    #expect(try await nodeCount() > before)
}

extension SceneRenderer {
    fileprivate var nodeCount: Int { engine.attachedNodes.count }

    fileprivate var busCutoff: Float { musicBus?.tone.bands[0].frequency ?? 0 }
}
