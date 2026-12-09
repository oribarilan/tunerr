import Foundation
import Testing

@testable import Conductor
@testable import Renderer

/// A renderer with a steady wind bed at level 1, loaded and playing from time 0.
private func windRenderer() async throws -> SceneRenderer {
    let renderer = try await renderer(beds: ["wind": [TestClip(seconds: 8, signal: .constant(0.2), channels: 2)]])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
    ])
    return renderer
}

@Test func pauseFadesTheSceneOutOverOneSecondAndThenPausesTheEngine() async throws {
    let renderer = try await windRenderer()
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.pause()
    try await renderer.render(seconds: 1, into: &output)

    let full = output.left(at: 0.45)
    #expect(full > 0.1)
    #expect(abs(output.left(at: 1.0) / full - 0.5) < 0.02)
    // The level steps every 10 ms, so the last block plays at 1% of full.
    #expect(output.left(at: 1.495) < full * 0.02)
    #expect(await renderer.engine.isRunning)
    // The ramp step at the end of the fade pauses the engine.
    await renderer.stepRamps()
    #expect(await !renderer.engine.isRunning)
}

@Test func playFadesTheSceneInOverOneSecond() async throws {
    let renderer = try await windRenderer()
    try await renderer.play()
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)

    let full = output.left(at: 1.4)
    #expect(full > 0.1)
    #expect(output.left(at: 0.01) < full * 0.05)
    #expect(abs(output.left(at: 0.5) / full - 0.5) < 0.05)
}

/// A random event Element, as the birds of a nature Scene, uses the same voice pool as a composed one.
@Test func eventsPlayAgainAfterPauseAndPlay() async throws {
    let renderer = try await renderer(events: ["birds": TestClip(seconds: 0.3, signal: .constant(0.2))])
    await renderer.apply([.setLevel(element: "birds", level: 1), event("birds", at: 0.2)])
    try await renderer.play(fadeSeconds: 0)
    var before = Output()
    try await renderer.render(seconds: 1, into: &before)
    await renderer.pause()
    try await renderer.render(seconds: 1, into: &before)
    await renderer.stepRamps()
    try await renderer.play(fadeSeconds: 0)
    var after = Output()
    try await renderer.render(seconds: 0.1, into: &after)
    await renderer.apply([event("birds", at: await renderer.time + 0.2)])
    try await renderer.render(seconds: 0.5, into: &after)

    let one = before.left(at: 0.35)
    #expect(one > 0.05)
    let onset = after.firstTime(above: one / 2)
    let start = try #require(onset, "No event after Play")
    #expect(start >= 0.3 && start < 0.305)
}

/// Play after Pause stops every voice, so a voice whose note rang into the pause is free again at once.
@Test func aFullPoolOfVoicesIsFreeAfterPauseAndPlay() async throws {
    let renderer = try await renderer(
        events: ["keys": TestClip(seconds: 10, signal: .constant(0.2))], voices: ["keys": 3])
    await renderer.apply([.setLevel(element: "keys", level: 1)] + (0..<3).map { _ in event("keys", at: 0.1) })
    try await renderer.play(fadeSeconds: 0)
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.pause(fadeSeconds: 0.1)
    try await renderer.render(seconds: 0.1, into: &output)
    await renderer.stepRamps()
    #expect(await !renderer.engine.isRunning)
    try await renderer.play(fadeSeconds: 0)
    let now = await renderer.time
    await renderer.apply((0..<3).map { _ in event("keys", at: now + 0.1) })

    #expect(await renderer.droppedEvents["keys"] == 0)
}

@Test func overallVolumeChangesTheWholeSceneAndNoElementLevel() async throws {
    let renderer = try await windRenderer()
    var output = Output()
    try await renderer.render(seconds: 0.5, into: &output)
    await renderer.setOverallVolume(0.5)
    try await renderer.render(seconds: 0.5, into: &output)

    // The square law: half the slider is a quarter of the level.
    #expect(abs(output.left(at: 0.9) / output.left(at: 0.4) - 0.25) < 0.01)
    #expect(await renderer.bedLevel("wind") == 1)
}

@Test func theSteadyClockGoesOnFromItsLastTimeAfterAJump() {
    var clock = SteadyClock()
    #expect(clock.read(0) == 0)
    #expect(clock.read(0.3) == 0.3)
    // The engine restarted: its clock starts again at 0.
    #expect(clock.read(0.01) == 0.3)
    #expect(abs(clock.read(0.11) - 0.4) < 1e-9)
    // The clock jumped ahead by a minute.
    #expect(abs(clock.read(60.11) - 0.4) < 1e-9)
    #expect(abs(clock.read(60.21) - 0.5) < 1e-9)
    #expect(abs(clock.seconds - 0.5) < 1e-9)
}

extension SceneRenderer {
    func bedLevel(_ element: String) -> Double? {
        beds[element]?.level.value(at: time)
    }
}

private struct StartFailure: Error {}

@Test func aFailedFirstStartLeavesTheRendererNotStartedSoThatPlayStartsAgainInFull() async throws {
    let scene = testScene(beds: ["wind": [TestClip(seconds: 8, signal: .constant(0.2), channels: 2)]])
    let clip = TestClip(seconds: 8, signal: .constant(0.2), channels: 2)
    let renderer = try SceneRenderer(scene: scene, loadClip: { _ in clip.buffer() }, offlineSampleRate: outputRate)
    await renderer.set(engineStartError: StartFailure())

    await #expect(throws: StartFailure.self) { try await renderer.play() }
    #expect(await !renderer.started)
    // The retry takes the full start path, which the resume path would skip. Offline, the full start leaves the
    // ramp loop to the tests, so the flag is the observable part.
    try await renderer.play()
    #expect(await renderer.started)
}
