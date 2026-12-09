import Testing

@testable import Conductor
@testable import Renderer

/// A renderer with one noise bed at level 1, its loop loaded.
private func noiseRenderer(_ bed: String) async throws -> SceneRenderer {
    let renderer = try await renderer(beds: [bed: [TestClip(seconds: 8, signal: .noise(amplitude: 0.3), channels: 2)]])
    try await renderer.startSilent()
    await renderer.applyAndLoad([
        crossfade(bed, to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: bed, level: 1),
    ])
    return renderer
}

/// The RMS of each 50 ms window from `from` up to `to`.
private func windows(_ output: Output, from: Double, to: Double) -> [Double] {
    stride(from: from, to: to - 0.049, by: 0.05).map { rms(output.left($0, $0 + 0.05)) }
}

@Test func aSceneSwitchFadesTheOldSceneOutAndTheNewOneInOverFourSecondsWithNoSilence() async throws {
    let old = try await noiseRenderer("forest")
    try await old.play()
    var oldOutput = Output()
    try await old.render(seconds: 1.5, into: &oldOutput)
    let full = rms(oldOutput.left(1, 1.5))

    // The new Scene starts silent with its bed loaded, so the ramp does not wait for a decode.
    let new = try await noiseRenderer("ocean")
    #expect(await new.loopsHeld(by: "ocean") == 1)
    var newOutput = Output()
    try await new.render(seconds: 0.5, into: &newOutput)
    #expect(rms(newOutput.left(0.1, 0.5)) == 0)

    try await new.play(fadeSeconds: 4)
    await old.pause(fadeSeconds: 4)
    oldOutput = Output()
    newOutput = Output()
    // The old engine pauses when its fade ends.
    try await old.render(seconds: 4, into: &oldOutput)
    try await new.render(seconds: 5, into: &newOutput)
    let sum = Output(left: zip(oldOutput.left, newOutput.left).map(+))

    #expect(full > 0.05)
    // Two unrelated sounds at half level each add up to about 0.7 of one at full level.
    #expect(windows(sum, from: 0, to: 4).allSatisfy { $0 > 0.6 * full })
    #expect(abs(rms(oldOutput.left(1.95, 2.05)) / full - 0.5) < 0.1)
    #expect(abs(rms(newOutput.left(1.95, 2.05)) / full - 0.5) < 0.1)
    #expect(rms(oldOutput.left(3.5, 3.6)) / full > 0.05)
    #expect(rms(newOutput.left(3.5, 3.6)) / full < 0.95)
    #expect(rms(oldOutput.left(3.95, 4)) < full * 0.03)
    await old.stepRamps()
    #expect(await !old.engine.isRunning)
    #expect(abs(rms(newOutput.left(4.1, 5)) / full - 1) < 0.1)
}
