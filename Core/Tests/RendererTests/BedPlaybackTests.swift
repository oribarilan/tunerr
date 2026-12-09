import AVFoundation
import Testing

@testable import Conductor
@testable import Renderer

@Test func atTheLoopPointTheBedStepsNoMoreThanAnywhereElseInTheClip() async throws {
    let clip = TestClip(seconds: 4, signal: .sineOnRise, channels: 2)
    // Trimmed by 80 ms at each end, then shortened by the 1 s fold (a quarter of the clip).
    let loop = try SceneRenderer.seamlessLoop(clip.buffer(), startPoint: 0, clip: "wind-0")
    #expect(loop.frameLength == 176_400 - 2 * 3528 - 44100)

    let renderer = try await renderer(beds: ["wind": [clip]])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.8), .setLevel(element: "wind", level: 1),
    ])
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)

    let loopPoint = output.index(Double(loop.frameLength) * 0.2 / 44100)
    let steps = zip(output.left, output.left.dropFirst()).map { abs($1 - $0) }
    // The output lags the loop by the chain's fixed delay: the limiter's 2 ms look-ahead and the rate conversion.
    let window = loopPoint..<(loopPoint + output.index(0.01))
    let atLoopPoint = try #require(steps[window].max())
    let elsewhere = try #require(
        steps.indices.filter { $0 > output.index(0.2) && !window.contains($0) }.map { steps[$0] }.max())
    #expect(atLoopPoint <= elsewhere)
    #expect(elsewhere > 0.005)
}

@Test func aBedStartsAtTheCommandedPointInItsRecording() async throws {
    let clip = TestClip(seconds: 8, signal: .position, channels: 2)
    let renderer = try await renderer(beds: ["wind": [clip]])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
    ])
    var output = Output()
    try await renderer.render(seconds: 0.3, into: &output)

    // The loop leaves out 80 ms at the start; half of the loop (8 s less 2 × 80 ms and the 2 s fold) follows.
    let position = (0.08 + 0.5 * (8 - 0.16 - 2)) / 8
    let played = Double(output.left(at: 0.2)) / outputGain
    #expect(abs(played - (position + 0.2 / 8)) < 0.002)
}

@Test func aRotationCrossfadesToTheNextVariantAndReleasesTheLastOne() async throws {
    let renderer = try await renderer(beds: [
        "wind": [
            TestClip(seconds: 8, signal: .constant(0.1), channels: 2),
            TestClip(seconds: 8, signal: .constant(0.3), channels: 2),
        ]
    ])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
    ])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.applyAndLoad([crossfade("wind", to: 1, at: 0.5, over: 1, startPoint: 0.5)])
    try await renderer.render(seconds: 1.5, into: &output)

    let unit = Float(outputGain)
    #expect(abs(output.left(at: 0.4) - 0.1 * unit) < 0.002)
    #expect(abs(output.left(at: 1.0) - 0.2 * unit) < 0.005)
    #expect(abs(output.left(at: 1.9) - 0.3 * unit) < 0.002)
    #expect(await renderer.loopsHeld(by: "wind") == 1)
}

@Test func aPreparedVariantFadesInAtTheCommandedTime() async throws {
    let renderer = try await renderer(beds: [
        "wind": [
            TestClip(seconds: 8, signal: .constant(0.1), channels: 2),
            TestClip(seconds: 8, signal: .constant(0.3), channels: 2),
        ]
    ])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
        .prepare(element: "wind", variant: 1, startPoint: 0.5),
    ])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    #expect(await renderer.loopsHeld(by: "wind") == 1)
    #expect(await renderer.preparedLoaded(for: "wind"))
    await renderer.applyAndLoad([crossfade("wind", to: 1, at: 0.8, over: 0.5, startPoint: 0.5)])
    try await renderer.render(seconds: 1.5, into: &output)

    let unit = Float(outputGain)
    #expect(abs(output.left(at: 0.79) - 0.1 * unit) < 0.001)
    #expect(abs(output.left(at: 1.05) - 0.2 * unit) < 0.005)
    #expect(abs(output.left(at: 1.4) - 0.3 * unit) < 0.001)
}

@Test func aLevelChangeFromZeroToOneTakesTheWholeRampTime() async throws {
    let renderer = try await renderer(beds: ["wind": [TestClip(seconds: 8, signal: .constant(0.2), channels: 2)]])
    await renderer.applyAndLoad([crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5)])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    #expect(output.left(0, 0.5).allSatisfy { $0 == 0 })

    await renderer.apply([.setLevel(element: "wind", level: 1)])
    try await renderer.render(seconds: 0.5, into: &output)
    let full = output.left(at: 0.95)
    let reached = try #require(output.firstTime(above: full * 0.99, from: 0.5))
    #expect(reached >= 0.5 + SceneRenderer.levelRampSeconds)
    #expect(reached < 0.5 + SceneRenderer.levelRampSeconds + 0.02)
    let halfway = output.left(at: 0.55)
    #expect(halfway > full * 0.3 && halfway < full * 0.7)
}

@Test func aGustCutoffMakesTheBedBrighter() async throws {
    let renderer = try await renderer(beds: [
        "wind": [TestClip(seconds: 8, signal: .noise(amplitude: 0.5), channels: 2)]
    ])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
        .setTone(element: "wind", cutoff: 1000),
    ])
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.apply([.setTone(element: "wind", cutoff: 18000)])
    try await renderer.render(seconds: 0.5, into: &output)

    #expect(brightness(output.left(0.8, 1)) > 3 * brightness(output.left(0.3, 0.5)))
}

@Test func aDecodedClipHasTheFramesOfItsFile() throws {
    let clip = TestClip(seconds: 0.5, signal: .position).buffer()
    let url = FileManager.default.temporaryDirectory.appending(path: "renderer-test-\(UUID().uuidString).caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let file = try AVAudioFile(forWriting: url, settings: clip.format.settings)
    try file.write(from: clip)
    file.close()

    let decoded = try SceneRenderer.decodeClip(at: url)
    #expect(decoded.frameLength == clip.frameLength)
    #expect(decoded.floatChannelData![0][11025] == clip.floatChannelData![0][11025])
}

@Test func aBedWithASpaceSendLeavesAReverbTailThatFollowsTheSendAndTheLevel() async throws {
    let noise = TestClip(seconds: 6, signal: .noise(amplitude: 0.5), channels: 2)
    /// The output 0.3 s after the level reaches 0, and 5 s after it, when any Space tail has died away.
    func tail(send: Double) async throws -> (early: Double, late: Double) {
        let renderer = try await renderer(beds: ["waves": [noise]], wet: 1, sends: ["waves": send])
        await renderer.applyAndLoad([
            crossfade("waves", to: 0, at: 0, over: 0, startPoint: 0), .setLevel(element: "waves", level: 1),
        ])
        var output = Output()
        try await renderer.render(seconds: 1, into: &output)
        await renderer.applyAndLoad([.setLevel(element: "waves", level: 0)])
        try await renderer.render(seconds: 5.5, into: &output)
        // The level ramps to 0 within 0.1 s, so only the Space plays on.
        return (rms(output.left(1.3, 1.6)), rms(output.left(6, 6.5)))
    }

    let none = try await tail(send: 0)
    let half = try await tail(send: 0.5)
    let quarter = try await tail(send: 0.25)
    #expect(none.early < 1e-5)
    #expect(half.early > 1e-3)
    // The tail follows the send: half the send, half the tail.
    #expect(abs(half.early / quarter.early - 2) < 0.2)
    // The send comes after the level, so at level 0 nothing goes to the Space and the output falls silent.
    #expect(half.late < 1e-5)
}
