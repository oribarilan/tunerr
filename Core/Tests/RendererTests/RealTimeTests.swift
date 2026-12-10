import AVFoundation
import Synchronization
import Testing

@testable import Conductor
@testable import Renderer

private let hasAudioOutput = {
    let engine = AVAudioEngine()
    return withExtendedLifetime(engine) { engine.outputNode.outputFormat(forBus: 0).sampleRate > 0 }
}()

/// In real time the render thread moves each node's render time while the actor reads them. This test lets render
/// cycles run between the clock reading and the schedule, which is the case a mix of two nodes' times gets wrong.
@Test(.enabled(if: hasAudioOutput, "Needs an audio output device"), .realTime)
func inRealTimeAnEventStartsAtItsTimeWhenRendersRunAfterTheClockReading() async throws {
    let clip = TestClip(seconds: 0.5, signal: .constant(0.2))
    let renderer = try SceneRenderer(scene: testScene(events: ["birds": clip]), loadClip: { _ in clip.buffer() })
    let onset = try await renderer.recordOnset(above: 0.03)
    try await renderer.start()
    // The level goes to 1 at once. A ramp would run on the renderer's clock, which stands still under load: it drops
    // each gap of more than 0.5 s between two readings.
    await renderer.setLevelNow(of: "birds", to: 1)
    guard try await renderer.waitUntilItAnswersOnTime() else {
        Issue.record("The renderer's actor did not answer on time within 6 minutes: the shared pool stayed full")
        return
    }

    let reading = await renderer.readClock()
    let readingTime = try await renderer.clockSeconds(atHostTime: #require(reading.hostTime))
    try await Task.sleep(for: .milliseconds(50))
    // A schedule after the event's time plays the clip late, at the next render. After the wait above, the schedule
    // came 53 to 64 ms after the reading in loaded full runs (up to 4.2 s without the wait), so the event is a second
    // ahead. The old lead, 0.3 s, matched `SceneConductor.lookaheadSeconds`; no test now checks that a schedule lands
    // within the production lookahead.
    let lead = 1.0
    let due = readingTime + lead
    let applied = await renderer.applyReadingClock([event("birds", at: reading.seconds + lead)], at: reading)
    try #require(applied < due, "The schedule came after the event's time, \((applied - due) * 1000) ms late")

    let onsetDeadline = ContinuousClock.now + .seconds(lead + 2)
    while onset.first.withLock({ $0 }) == nil, ContinuousClock.now < onsetDeadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    let sample = try #require(onset.first.withLock { $0 })
    let started = await renderer.clockSeconds(atNodeSample: sample)
    // The onset and the event's time are both on the clock player's own time. The tap is before the limiter, so only
    // the varispeed's resampling delay (about 1 ms) remains.
    #expect(started >= due && started < due + 0.005, "\((started - due) * 1000) ms")
}

/// The first node sample time at which the master goes above a level.
final class Onset: Sendable {
    let first = Mutex<AVAudioFramePosition?>(nil)
}

extension SceneRenderer {
    /// Taps the master to find when sound starts, and mutes the output so the test makes no sound.
    func recordOnset(above threshold: Float) throws -> Onset {
        let onset = Onset()
        engine.mainMixerNode.outputVolume = 0
        try master.installAudioTap(onBus: 0, bufferSize: 512, format: nil) { buffer, when in
            guard case .float(let samples) = buffer.channelData(0),
                let index = (0..<buffer.frameLength).first(where: { samples[$0] > threshold })
            else { return }
            onset.first.withLock { $0 = $0 ?? when.sampleTime + AVAudioFramePosition(index) }
        }
        return onset
    }

    /// The clock player's time at a node sample time. Unlike `time`, it keeps any gap the steady clock drops.
    func clockSeconds(atNodeSample sample: AVAudioFramePosition) -> Double {
        let rate = clock.outputFormat(forBus: 0).sampleRate
        return clockSeconds(at: AVAudioTime(sampleTime: sample, atRate: rate))
    }

    /// Waits until the actor answers a 10 ms sleep within 20 ms five times in a row. The gate keeps the heavy tests
    /// out, but RendererTests' many short offline tests fill the shared pool too: for about 20 s on a fast Mac, and
    /// for more than 30 s on a CI machine. The wait ends only after the whole RendererTests run would have, about
    /// 5 minutes on a CI machine.
    nonisolated func waitUntilItAnswersOnTime() async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(360)
        var onTime = 0
        while onTime < 5 {
            guard ContinuousClock.now < deadline else { return false }
            let start = ContinuousClock.now
            try await Task.sleep(for: .milliseconds(10))
            _ = await time
            onTime = ContinuousClock.now - start < .milliseconds(20) ? onTime + 1 : 0
        }
        return true
    }

    func setLevelNow(of element: String, to level: Double) {
        events[element]?.level = Ramp(level)
    }

    /// Applies the Commands and returns the clock player's time of the last render after that.
    func applyReadingClock(_ commands: [Command], at reading: ClockReading) -> Double {
        apply(commands, at: reading)
        return clockSeconds(atNodeSample: clock.lastRenderTime!.sampleTime)
    }

    func clockSeconds(atHostTime hostTime: UInt64) -> Double {
        clockSeconds(at: AVAudioTime(hostTime: hostTime))
    }

    private func clockSeconds(at nodeTime: AVAudioTime) -> Double {
        let player = clock.playerTime(forNodeTime: nodeTime)!
        return Double(player.sampleTime) / player.sampleRate
    }
}

@Test(.enabled(if: hasAudioOutput, "Needs an audio output device"))
func stoppingFadesOutThenEndsTheEngineAndTheRenderersTasks() async throws {
    let clip = TestClip(seconds: 2, signal: .constant(0.2), channels: 2)
    let renderer = try SceneRenderer(scene: testScene(beds: ["wind": [clip]]), loadClip: { _ in clip.buffer() })
    await renderer.mute()
    try await renderer.play()
    await renderer.stop()
    let ramps = try #require(await renderer.rampTask)
    let watch = try #require(await renderer.watchTask)

    #expect(ramps.isCancelled && watch.isCancelled)
    // Both loops end, so neither keeps the renderer alive.
    await ramps.value
    await watch.value
    #expect(await !renderer.engine.isRunning)
}

extension SceneRenderer {
    /// Mutes the output so that a test makes no sound.
    func mute() {
        engine.mainMixerNode.outputVolume = 0
    }
}
