import CoreAudio
import Foundation
import Testing

@testable import Conductor
@testable import Renderer

/// A renderer that plays a steady wind bed, offline.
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

@Test func anInterruptionPausesTheSceneAndItResumesWithAFadeWhenTheSystemSaysSo() async throws {
    let renderer = try await playingRenderer()
    var changes = renderer.changes.makeAsyncIterator()

    await renderer.handle(.interruptionBegan)
    #expect(await changes.next() == .paused)
    #expect(await renderer.state == Playback(playing: false, running: false))

    await renderer.handle(.interruptionEnded(shouldResume: true))
    #expect(await changes.next() == .resumed)
    #expect(await renderer.state == Playback(playing: true, running: true))
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)
    #expect(output.left(at: 0.01) < output.left(at: 1.4) * 0.05)
}

@Test func anInterruptionThatEndsWithoutResumeLeavesTheScenePaused() async throws {
    let renderer = try await playingRenderer()
    await renderer.handle(.interruptionBegan)
    await renderer.handle(.interruptionEnded(shouldResume: false))
    #expect(await renderer.state == Playback(playing: false, running: false))
}

@Test func anInterruptionWhilePausedDoesNotStartTheScene() async throws {
    let renderer = try await playingRenderer()
    await renderer.pause()
    await renderer.handle(.interruptionBegan)
    await renderer.handle(.interruptionEnded(shouldResume: true))
    #expect(await !renderer.playing)
}

@Test func unpluggedHeadphonesPauseTheScene() async throws {
    let renderer = try await playingRenderer()
    var changes = renderer.changes.makeAsyncIterator()
    await renderer.handle(.routeChanged(oldDeviceUnavailable: true))
    #expect(await changes.next() == .paused)
    #expect(await renderer.state == Playback(playing: false, running: false))
}

@Test func anotherRouteChangeKeepsTheScenePlaying() async throws {
    let renderer = try await playingRenderer()
    await renderer.handle(.routeChanged(oldDeviceUnavailable: false))
    #expect(await renderer.state == Playback(playing: true, running: true))
}

@Test func aStoppedEngineStartsAgainWithAFadeInAfterAConfigurationChange() async throws {
    let renderer = try await playingRenderer()
    var changes = renderer.changes.makeAsyncIterator()
    await renderer.stopEngine()
    await renderer.handle(.configurationChanged)
    #expect(await changes.next() == .resumed)
    #expect(await renderer.state == Playback(playing: true, running: true))
    var output = Output()
    try await renderer.render(seconds: 1.5, into: &output)
    #expect(output.left(at: 0.01) < output.left(at: 1.4) * 0.05)
    #expect(output.left(at: 1.4) > 0.1)
}

#if os(macOS)
    @Test func onAMacTheScenePausesWhenTheOutputDeviceInUseGoesAway() async throws {
        let renderer = try await playingRenderer()
        var changes = renderer.changes.makeAsyncIterator()
        // No device has this id, as after the headphones that had it were unplugged.
        await renderer.set(outputDevice: 0xFFFF_FFF0)
        await renderer.stopEngine()
        await renderer.handle(.configurationChanged)
        #expect(await changes.next() == .paused)
        #expect(await renderer.state == Playback(playing: false, running: false))
    }

    /// The Mac's default output device, or nil when it has none.
    private func defaultOutputDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
        return status == noErr && device != 0 ? device : nil
    }

    @Test(.enabled(if: defaultOutputDevice() != nil, "Needs an output device"))
    func onAMacTheSceneGoesOnWhenTheOutputDeviceInUseStays() async throws {
        let renderer = try await playingRenderer()
        // The old output still exists, as when the listener picks another one.
        await renderer.set(outputDevice: defaultOutputDevice())
        await renderer.stopEngine()
        await renderer.handle(.configurationChanged)
        #expect(await renderer.state == Playback(playing: true, running: true))
    }
#endif

private struct Playback: Equatable {
    var playing: Bool
    var running: Bool
}

extension SceneRenderer {
    fileprivate var state: Playback { Playback(playing: playing, running: engine.isRunning) }

    /// Stops the engine as a change of audio hardware does.
    fileprivate func stopEngine() { engine.stop() }

    #if os(macOS)
        fileprivate func set(outputDevice device: AudioDeviceID?) { outputDevice = device }
    #endif
}
