import Foundation
import Testing

@testable import Conductor
@testable import Renderer

@Test func aReleasedNoteIsSilentFortyMillisecondsAfterItsRelease() async throws {
    let renderer = try await renderer(events: ["keys": TestClip(seconds: 2, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "keys", level: 1), event("keys", at: 0, release: 0.5)])
    var output = Output()
    try await renderer.render(seconds: 1, into: &output)

    #expect(output.left(at: 0.4) > 0.05)
    #expect(rms(output.left(0.54, 0.6)) < gain(db: -60))
}

@Test(arguments: [1, 3]) func aReleasedNoteFadesOverThirtyMillisecondsWithNoClick(stepEvery: Int) async throws {
    let renderer = try await renderer(events: ["keys": TestClip(seconds: 2, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "keys", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output, stepEvery: stepEvery)
    await renderer.apply([event("keys", at: 0.2, release: 0.7)])
    try await renderer.render(seconds: 0.9, into: &output, stepEvery: stepEvery)

    let full = output.left(at: 0.6)
    let after = output.left(0.7, 0.8)
    let largestDrop = zip(after, after.dropFirst()).map { $0 - $1 }.max()!
    #expect(largestDrop <= full * 0.01)
    // The chain delays the fade as it delays the start.
    let delay = try #require(output.firstTime(above: full / 2, from: 0.15)) - 0.2
    #expect(abs(output.left(at: 0.715 + delay) / full - 0.5) < 0.05)
}

@Test func aNoteReleasedBeforeItCanFadeDoesNotPlay() async throws {
    let renderer = try await renderer(events: ["keys": TestClip(seconds: 2, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "keys", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.apply([event("keys", at: 0.2, release: 0.17)])
    try await renderer.render(seconds: 0.4, into: &output)

    #expect(output.left.allSatisfy { $0 == 0 })
}

@Test func aReleasedVoiceIsFreeForTheNextNote() async throws {
    let renderer = try await renderer(
        events: ["keys": TestClip(seconds: 2, signal: .constant(0.2))], voices: ["keys": 1])
    await renderer.apply([.setLevel(element: "keys", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.apply([event("keys", at: 0.2, release: 0.3)])
    try await renderer.render(seconds: 0.3, into: &output)
    await renderer.apply([event("keys", at: 0.6)])
    try await renderer.render(seconds: 0.5, into: &output)

    let one = output.left(at: 0.25)
    // The released note does not come back when the voice takes the next one.
    #expect(rms(output.left(0.4, 0.6)) < gain(db: -60))
    let next = try #require(output.firstTime(above: one / 2, from: 0.4))
    #expect(next >= 0.6 && next < 0.605)
    #expect(abs(output.left(at: 0.8) / one - 1) < 0.01)
}

@Test func anElementWithSixteenVoicesPlaysSixteenOverlappingNotes() async throws {
    let renderer = try await renderer(
        events: ["keys": TestClip(seconds: 1, signal: .constant(0.02))], voices: ["keys": 16])
    await renderer.apply([.setLevel(element: "keys", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.apply((0..<16).map { event("keys", at: 0.2 + Double($0) * 0.01) })
    try await renderer.render(seconds: 0.5, into: &output)

    let one = output.left(at: 0.205)
    #expect(abs(output.left(at: 0.5) / one - 16) < 0.1)
}

@Test func aWobbleModulatesTheLevelAtItsRate() async throws {
    let renderer = try await renderer(events: ["keys": TestClip(seconds: 6, signal: .constant(0.2))])
    await renderer.apply([
        .setLevel(element: "keys", level: 1), .setWobble(element: "keys", rate: 3.4, depth: 0.12), event("keys", at: 0),
    ])
    var output = Output()
    try await renderer.render(seconds: 5.6, into: &output)

    // The RMS of each 10 ms block from 0.5 s to 5.5 s.
    let envelope = stride(from: 0.5, to: 5.5, by: 0.01).map { rms(output.left($0, $0 + 0.01)) }
    let mean = envelope.reduce(0, +) / Double(envelope.count)
    let swing = (envelope.max()! - envelope.min()!) / 2 / mean
    #expect(abs(swing - 0.12) <= 0.03)
    #expect(abs(dominantFrequency(envelope, mean: mean, rate: 100) - 3.4) <= 0.2)
    let largestStep = zip(envelope, envelope.dropFirst()).map { abs($1 / $0 - 1) }.max()!
    #expect(largestStep <= 0.03)
}

@Test func withSleepAComposedNoteStartsAtItsLevel() async throws {
    let renderer = try await renderer(
        events: ["keys": TestClip(seconds: 1, signal: .constant(0.2))], composed: ["keys"])
    await renderer.setPurpose(.sleep)
    await renderer.apply([.setLevel(element: "keys", level: 1)])
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)
    await renderer.apply([event("keys", at: 1.605)])
    try await renderer.render(seconds: 1, into: &output)

    let full = output.left(at: 2.2)
    let reached = try #require(output.firstTime(above: full * 0.99, from: 1.5))
    #expect(reached < 1.605 + 0.01)
}

/// A composed Element's music Distance moves its Space send and its low-pass, not its level: a 200 Hz tone, far below
/// the farthest cutoff, keeps its dry level, and its reverb gets louder.
@Test func aMusicDistanceChangesTheReverbSendNotTheDryLevel() async throws {
    func render(distance: Double, wet: Double) async throws -> Output {
        let renderer = try await renderer(
            events: ["keys": TestClip(seconds: 0.5, signal: .sine(frequency: 200, amplitude: 0.2))], wet: wet,
            composed: ["keys"], musicDistances: ["keys": lofiDistance])
        await renderer.apply([.setLevel(element: "keys", level: 1), event("keys", at: 0.1, distance: distance)])
        var output = Output()
        try await renderer.render(seconds: 2, into: &output)
        return output
    }
    let dryNear = rms(try await render(distance: 0, wet: 0).left(0.2, 0.5))
    let dryFar = rms(try await render(distance: 1, wet: 0).left(0.2, 0.5))
    #expect(dryNear > 0.05)
    #expect(abs(20 * log10(dryFar / dryNear)) < 0.5)
    // The tone ends at 0.6 s; after it only the reverb sounds.
    let wetNear = rms(try await render(distance: 0, wet: 1).left(0.7, 1.5))
    let wetFar = rms(try await render(distance: 1, wet: 1).left(0.7, 1.5))
    #expect(wetFar > wetNear * 4)
}

/// The frequency from 1 Hz to 10 Hz, in steps of 0.01 Hz, where the samples taken at `rate` have the most energy.
private func dominantFrequency(_ samples: [Double], mean: Double, rate: Double) -> Double {
    func energy(at frequency: Double) -> Double {
        var real = 0.0
        var imaginary = 0.0
        for (index, sample) in samples.enumerated() {
            let phase = 2 * .pi * frequency * Double(index) / rate
            real += (sample - mean) * cos(phase)
            imaginary += (sample - mean) * sin(phase)
        }
        return real * real + imaginary * imaginary
    }
    return stride(from: 1.0, through: 10, by: 0.01).max { energy(at: $0) < energy(at: $1) }!
}
