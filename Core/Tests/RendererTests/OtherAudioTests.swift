import Testing

@testable import Conductor
@testable import Renderer

/// A renderer that plays a steady wind bed, offline, past its fade-in.
private func playingRenderer() async throws -> SceneRenderer {
    let renderer = try await renderer(beds: ["wind": [TestClip(seconds: 8, signal: .constant(0.2), channels: 2)]])
    await renderer.applyAndLoad([
        crossfade("wind", to: 0, at: 0, over: 0, startPoint: 0.5), .setLevel(element: "wind", level: 1),
    ])
    try await renderer.play()
    var output = Output()
    try await renderer.render(seconds: 1.2, into: &output)
    return renderer
}

@Test func onlyPauseOtherAudioStopsTheOtherAppAndOnlyDuckGetsQuieter() {
    #expect(OtherAudioMode.duck.mixesWithOthers && OtherAudioMode.duck.ducks)
    #expect(!OtherAudioMode.pause.mixesWithOthers && !OtherAudioMode.pause.ducks)
    #expect(OtherAudioMode.alongside.mixesWithOthers && !OtherAudioMode.alongside.ducks)
}

@Test func inDuckModeTheSceneGets12DbQuieterWhileOtherAudioPlaysAndComesBackAfter() async throws {
    let renderer = try await playingRenderer()
    let full = await renderer.masterVolume
    let ducked = gain(db: -12)
    var output = Output()
    await renderer.handle(.otherAudioHint(silenceSecondary: true))
    // The level ramps over a second, with no jump.
    try await renderer.render(seconds: 0.5, into: &output)
    #expect(abs(await renderer.masterVolume / full - (1 + ducked) / 2) < 0.02)
    try await renderer.render(seconds: 0.6, into: &output)
    #expect(abs(await renderer.masterVolume / full - ducked) < 0.001)
    await renderer.handle(.otherAudioHint(silenceSecondary: false))
    try await renderer.render(seconds: 1.1, into: &output)
    #expect(abs(await renderer.masterVolume / full - 1) < 0.001)
}

@Test func playAlongsideKeepsTheLevelWhileOtherAudioPlays() async throws {
    let renderer = try await playingRenderer()
    let full = await renderer.masterVolume
    await renderer.setOtherAudioMode(.alongside)
    await renderer.handle(.otherAudioHint(silenceSecondary: true))
    var output = Output()
    try await renderer.render(seconds: 1.1, into: &output)
    #expect(abs(await renderer.masterVolume / full - 1) < 0.001)
}

@Test func leavingDuckModeWhileDuckedRaisesTheLevel() async throws {
    let renderer = try await playingRenderer()
    let full = await renderer.masterVolume
    await renderer.handle(.otherAudioHint(silenceSecondary: true))
    var output = Output()
    try await renderer.render(seconds: 1.1, into: &output)
    #expect(abs(await renderer.masterVolume / full - gain(db: -12)) < 0.001)
    await renderer.setOtherAudioMode(.alongside)
    try await renderer.render(seconds: 1.1, into: &output)
    #expect(abs(await renderer.masterVolume / full - 1) < 0.001)
}

#if os(macOS)
    @Test func theMacWatcherIgnoresTunerrsOwnProcess() {
        let watcher = OtherAudioWatcher(ownPID: 100) { [AudioProcess(pid: 100, playsOutput: true)] }
        #expect(!watcher.othersPlay())
    }

    @Test func theMacWatcherSeesOtherAudioWhenAnyOtherProcessPlaysToAnOutput() {
        let watcher = OtherAudioWatcher(ownPID: 100) {
            [
                AudioProcess(pid: 100, playsOutput: true), AudioProcess(pid: 200, playsOutput: false),
                AudioProcess(pid: 300, playsOutput: true),
            ]
        }
        #expect(watcher.othersPlay())
    }

    @Test func theMacWatcherSeesNoOtherAudioWhenNoOtherProcessPlaysToAnOutput() {
        let watcher = OtherAudioWatcher(ownPID: 100) {
            [AudioProcess(pid: 100, playsOutput: false), AudioProcess(pid: 200, playsOutput: false)]
        }
        #expect(!watcher.othersPlay())
        #expect(!OtherAudioWatcher(ownPID: 100) { [] }.othersPlay())
    }

    @Test func onTheMacTheWatcherDucksTheSceneWhileAnotherAppPlaysAndBringsItBackAfter() async throws {
        let renderer = try await playingRenderer()
        let full = await renderer.masterVolume
        let others = OtherAudio()
        await renderer.watch(others)
        others.plays = true
        await renderer.checkOtherAudio()
        var output = Output()
        try await renderer.render(seconds: 1.1, into: &output)
        #expect(abs(await renderer.masterVolume / full - gain(db: -12)) < 0.001)
        others.plays = false
        await renderer.checkOtherAudio()
        try await renderer.render(seconds: 1.1, into: &output)
        #expect(abs(await renderer.masterVolume / full - 1) < 0.001)
    }

    @Test func onTheMacASceneThatStartsWhileAnotherAppPlaysStartsDucked() async throws {
        let renderer = try await renderer(beds: ["wind": [TestClip(seconds: 8, signal: .constant(0.2), channels: 2)]])
        let others = OtherAudio()
        others.plays = true
        await renderer.watch(others)
        try await renderer.play()
        #expect(await renderer.ducked)
    }

    /// Whether another app plays, as a test sets it.
    private final class OtherAudio: @unchecked Sendable {
        var plays = false
    }

    extension SceneRenderer {
        fileprivate func watch(_ others: OtherAudio) {
            otherAudioWatcher = OtherAudioWatcher(ownPID: 1) { [AudioProcess(pid: 2, playsOutput: others.plays)] }
        }
    }
#endif

extension SceneRenderer {
    /// The master gain that the last ramp step set.
    fileprivate var masterVolume: Double { Double(master.outputVolume) }
}
