import AVFoundation
import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

private func db(_ ratio: Double) -> Double { 20 * log10(ratio) }

/// The power from 4 kHz to 16 kHz.
private func highPower(_ samples: ArraySlice<Float>) -> Double {
    octaveBandPowers(Array(samples), rate: outputRate, from: 4000, bands: 2).reduce(0, +)
}

/// The amplitude of the sine at `frequency` in the samples, which hold a whole number of its cycles.
private func amplitude(at frequency: Double, in samples: ArraySlice<Float>) -> Double {
    var real = 0.0
    var imaginary = 0.0
    for (index, sample) in samples.enumerated() {
        let phase = 2 * .pi * frequency * Double(index) / outputRate
        real += Double(sample) * cos(phase)
        imaginary += Double(sample) * sin(phase)
    }
    return 2 * (real * real + imaginary * imaginary).squareRoot() / Double(samples.count)
}

private func note(_ element: String, variant: Int = 0, at time: Double, distance: Double = 0, hold: Hold? = nil)
    -> Command
{
    .play(
        EventPlay(
            element: element, variant: variant, clip: 0, time: time, pan: 0, distance: distance, rate: 1, level: 1,
            hold: hold))
}

private let noise = TestClip(seconds: 2, signal: .noise(amplitude: 0.2))

/// Two notes on two voices of a noise Element; the tone comes while they sound.
@Test func theLayerToneDullsEveryVoiceOfTheElement() async throws {
    func render(tone: Double?) async throws -> Output {
        let renderer = try await renderer(
            events: ["pad": noise], composed: ["pad"], musicDistances: ["pad": lofiDistance])
        await renderer.apply([.setLevel(element: "pad", level: 1), note("pad", at: 0.1), note("pad", at: 0.15)])
        var output = Output()
        try await renderer.render(seconds: 0.5, into: &output)
        if let tone { await renderer.apply([.setTone(element: "pad", cutoff: tone)]) }
        try await renderer.render(seconds: 1.5, into: &output)
        return output
    }
    let open = highPower(try await render(tone: nil).left(0.7, 1.9))
    let dull = highPower(try await render(tone: 500).left(0.7, 1.9))
    #expect(open > 0)
    #expect(db(dull / open) / 2 <= -20, "\(db(dull / open) / 2) dB")
}

@Test func theLowerOfDistanceAndLayerToneWins() async throws {
    let distance = MusicDistance(sendNear: 0, sendFar: 0, cutoffNear: 1000, cutoffFar: 1000)
    func render(tone: Double?) async throws -> Output {
        let renderer = try await renderer(events: ["pad": noise], composed: ["pad"], musicDistances: ["pad": distance])
        await renderer.apply(
            [.setLevel(element: "pad", level: 1), note("pad", at: 0.1)]
                + (tone.map { [.setTone(element: "pad", cutoff: $0)] } ?? []))
        var output = Output()
        try await renderer.render(seconds: 1, into: &output)
        return output
    }
    let alone = try await render(tone: nil)
    let withTone = try await render(tone: 8000)
    #expect(rms(alone.left(0.2, 1)) > 0.01)
    #expect(alone.left == withTone.left)
    // A lower tone does change it.
    #expect(try await render(tone: 500).left != alone.left)
}

/// A renderer for a composed Element "chord" with the variants of the voices "root" (`root`) and "fifth" (`fifth`).
private func chordRenderer(root: TestClip, fifth: TestClip) async throws -> SceneRenderer {
    let clips = ["chord-0": root, "chord-1": fifth]
    var scene = testScene(events: ["chord": root])
    scene.elements[0].timing = .composed
    scene.elements[0].musicDistance = lofiDistance
    scene.elements[0].sound.variants = ["root", "fifth"].enumerated().map { index, voice in
        var variant = Variant(source: "chord", clips: [Clip(file: "chord-\(index)", duration: 2)])
        variant.voice = voice
        return variant
    }
    let renderer = try SceneRenderer(scene: scene, loadClip: { clips[$0]!.buffer() }, offlineSampleRate: outputRate)
    try await renderer.startEngine()
    return renderer
}

/// The brightness of each 10 ms block from `from`, for `count` blocks.
private func brightnessBlocks(_ output: Output, from: Double, count: Int) -> [Double] {
    (0..<count).map { brightness(output.left(from + Double($0) * 0.01, from + Double($0 + 1) * 0.01)) }
}

@Test func aNoteGainForOneVoiceChangesOnlyThatVoice() async throws {
    func render(fifthGain: Double?) async throws -> Output {
        let renderer = try await chordRenderer(
            root: TestClip(seconds: 2, signal: .sine(frequency: 200, amplitude: 0.2)),
            fifth: TestClip(seconds: 2, signal: .sine(frequency: 300, amplitude: 0.2)))
        await renderer.apply(
            [.setLevel(element: "chord", level: 1), note("chord", at: 0.2), note("chord", variant: 1, at: 0.2)]
                + (fifthGain.map { [.setNoteGain(element: "chord", voice: "fifth", gain: $0)] } ?? []))
        var output = Output()
        try await renderer.render(seconds: 1.5, into: &output)
        return output
    }
    // 0.5 s holds 100 cycles of the root and 150 of the fifth.
    let both = try await render(fifthGain: nil).left(0.5, 1)
    let muted = try await render(fifthGain: 0).left(0.5, 1)
    #expect(amplitude(at: 300, in: both) > 0.05)
    #expect(amplitude(at: 300, in: muted) < amplitude(at: 300, in: both) * gain(db: -60))
    #expect(abs(db(amplitude(at: 200, in: muted) / amplitude(at: 200, in: both))) < 0.5)
}

/// A voice gain moves over `levelRampSeconds`: halfway through, the voice is at about half its level.
@Test func aVoiceGainRampsRatherThanJumps() async throws {
    let renderer = try await chordRenderer(
        root: TestClip(seconds: 2, signal: .constant(0.2)), fifth: TestClip(seconds: 2, signal: .constant(0.2)))
    await renderer.apply([.setLevel(element: "chord", level: 1), note("chord", variant: 1, at: 0.1)])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.apply([.setNoteGain(element: "chord", voice: "fifth", gain: 0)])
    try await renderer.render(seconds: 0.3, into: &output)

    let full = rms(output.left(0.4, 0.5))
    #expect(full > 0.05)
    let half = rms(output.left(0.55, 0.56)) / full
    #expect(half > 0.3 && half < 0.7, "\(half)")
    #expect(rms(output.left(0.62, 0.8)) < full * gain(db: -60))
}

/// A noise note sounds at Distance 0 (cutoff 18 kHz). At 0.5 s the tone `first` comes, and the tone `then` at 1 s.
private func toneRamp(first: Double, then: Double? = nil) async throws -> Output {
    let renderer = try await renderer(events: ["pad": noise], composed: ["pad"], musicDistances: ["pad": lofiDistance])
    await renderer.apply([.setLevel(element: "pad", level: 1), note("pad", at: 0.1)])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.apply([.setTone(element: "pad", cutoff: first)])
    try await renderer.render(seconds: 0.5, into: &output)
    if let then { await renderer.apply([.setTone(element: "pad", cutoff: then)]) }
    try await renderer.render(seconds: 0.5, into: &output)
    return output
}

/// The first tone ramps from the top of the Distance cutoff range, so the sounding note does not dull in one step, and
/// it is dull once `levelRampSeconds` has passed.
@Test func theFirstLayerToneRampsOverTheRampTime() async throws {
    let output = try await toneRamp(first: 500)
    let open = brightness(output.left(0.3, 0.5))
    let dull = brightness(output.left(0.7, 0.9))
    #expect(dull < open / 4, "open \(open), dull \(dull)")
    // The low-pass smooths a jump over about 30 ms, so 40 ms on the note is still bright only with a ramp. It
    // settles a few blocks after the ramp ends at 0.6 s.
    let ramp = brightnessBlocks(output, from: 0.5, count: 16)
    #expect(ramp[4] > (open + dull) / 2, "\(ramp)")
    #expect(ramp[15] < dull * 1.2, "\(ramp)")
}

@Test func aSecondLayerToneRampsOverTheRampTime() async throws {
    let output = try await toneRamp(first: 500, then: 18000)
    let dull = brightness(output.left(0.8, 1))
    let open = brightness(output.left(1.2, 1.4))
    #expect(dull < open / 4, "open \(open), dull \(dull)")
    // After a jump the note is bright again within 30 ms.
    let ramp = brightnessBlocks(output, from: 1, count: 16)
    #expect(ramp[3] < (open + dull) / 2, "\(ramp)")
    #expect(ramp[15] > open * 0.8, "\(ramp)")
}

/// Spec "Held notes after Pause and at any Volume": a sounding held note follows the layer tone within 0.2 s.
@Test func theLayerToneReachesAHeldNote() async throws {
    let renderer = try await renderer(
        events: ["pad": noise], composed: ["pad"], musicDistances: ["pad": lofiDistance], loops: ["pad"])
    await renderer.apply([
        .setLevel(element: "pad", level: 1), note("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
    ])
    var output = Output()
    try await renderer.render(seconds: 1, into: &output)
    await renderer.apply([.setTone(element: "pad", cutoff: 500)])
    try await renderer.render(seconds: 0.8, into: &output)

    #expect(db(highPower(output.left(1.2, 1.7)) / highPower(output.left(0.5, 1))) / 2 <= -20)
}

@Test func aDryFarDbLowersTheDryLevelWithDistance() async throws {
    let distance = MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800, dryFarDb: -14)
    func dry(at distanceValue: Double) async throws -> Double {
        let renderer = try await renderer(
            events: ["keys": TestClip(seconds: 0.5, signal: .sine(frequency: 200, amplitude: 0.2))],
            composed: ["keys"], musicDistances: ["keys": distance])
        await renderer.apply([.setLevel(element: "keys", level: 1), note("keys", at: 0.1, distance: distanceValue)])
        var output = Output()
        try await renderer.render(seconds: 1, into: &output)
        return rms(output.left(0.2, 0.5))
    }
    let near = try await dry(at: 0)
    #expect(near > 0.05)
    #expect(abs(db(try await dry(at: 1) / near) + 14) <= 0.5)
}

/// Review Focus 3: a held note moves to the Element's new Distance within 0.2 s. It dulls in tone, its dry level falls
/// by `dryFarDb` and its Space send grows. The Distance moves at 1 s.
@Test func setHeldDistanceMovesASoundingHeldNote() async throws {
    let distance = MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800, dryFarDb: -14)
    func render(_ clip: TestClip, wet: Double) async throws -> Output {
        let renderer = try await renderer(
            events: ["pad": clip], wet: wet, composed: ["pad"], musicDistances: ["pad": distance], loops: ["pad"])
        await renderer.apply([
            .setLevel(element: "pad", level: 1), note("pad", at: 0.1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
        ])
        var output = Output()
        try await renderer.render(seconds: 1, into: &output)
        await renderer.apply([.setHeldDistance(element: "pad", distance: 1)])
        try await renderer.render(seconds: 0.8, into: &output)
        return output
    }
    let noisy = try await render(noise, wet: 0)
    #expect(db(highPower(noisy.left(1.2, 1.7)) / highPower(noisy.left(0.5, 1))) / 2 <= -10)

    // 0.4 s holds 80 cycles of the 200 Hz sine.
    let sine = TestClip(seconds: 2, signal: .sine(frequency: 200, amplitude: 0.2))
    let dry = try await render(sine, wet: 0)
    #expect(rms(dry.left(0.6, 1)) > 0.05)
    #expect(abs(db(rms(dry.left(1.2, 1.6)) / rms(dry.left(0.6, 1))) + 14) <= 0.5)

    // The reverb is the output with the Space less the output without it.
    let wet = try await render(sine, wet: 1)
    let reverb = zip(wet.left, dry.left).map { $0 - $1 }
    let output = Output(left: reverb, right: reverb)
    #expect(rms(output.left(1.2, 1.6)) > rms(output.left(0.6, 1)) * 4)
}

/// A held note sent at 0 s for 1 s takes the Distance that comes at 0.5 s, before it sounds: its dry level is
/// `dryFarDb` lower than the same note's without the move.
@Test func setHeldDistanceReachesAHeldNoteNotYetSounding() async throws {
    let distance = MusicDistance(sendNear: 0.03, sendFar: 0.53, cutoffNear: 18000, cutoffFar: 1800, dryFarDb: -14)
    func dry(moved: Bool) async throws -> Double {
        let renderer = try await renderer(
            events: ["pad": TestClip(seconds: 2, signal: .sine(frequency: 200, amplitude: 0.2))], composed: ["pad"],
            musicDistances: ["pad": distance], loops: ["pad"])
        await renderer.apply([
            .setLevel(element: "pad", level: 1), note("pad", at: 1, hold: Hold(fadeIn: 0.1, fadeOut: 1)),
        ])
        var output = Output()
        try await renderer.render(seconds: 0.5, into: &output)
        if moved { await renderer.apply([.setHeldDistance(element: "pad", distance: 1)]) }
        try await renderer.render(seconds: 1.3, into: &output)
        #expect(rms(output.left(0, 0.95)) == 0)
        // 0.4 s holds 80 cycles of the 200 Hz sine.
        return rms(output.left(1.3, 1.7))
    }
    let near = try await dry(moved: false)
    #expect(near > 0.05)
    #expect(abs(db(try await dry(moved: true) / near) + 14) <= 0.5)
}

/// Forest renders sample for sample as it did before composed layers got a tone, a gain per voice and a dry level:
/// the hash of its samples is the one taken before that change.
///
/// Take the hash again only for an intended change to Forest or to the event path, or for an OS change to Apple's DSP
/// that also changes the hash on the commit before yours. To take it, run this test and copy the new hash from the
/// failure into `expected`.
@Test(.needsRecordings) func aSceneWithoutMusicIsUnchanged() async throws {
    let expected: UInt64 = 0x622b_70fe_78e8_40b2
    let (output, plays, _) = try await render(try bundledScene("forest"), seconds: 10, seed: 3)
    #expect(!plays.isEmpty)
    var hash: UInt64 = 0xcbf2_9ce4_8422_2325
    for sample in output.left + output.right {
        hash = (hash ^ UInt64(sample.bitPattern)) &* 0x100_0000_01b3
    }
    #expect(
        hash == expected,
        """
        Forest hash was \(String(expected, radix: 16)), is now \(String(hash, radix: 16)) (\(plays.count) plays). \
        Take it again only for an intended change to Forest or the event path, or an OS DSP change that also shows \
        on the commit before yours.
        """)
}
