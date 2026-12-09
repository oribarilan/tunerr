import Foundation
import TestSupport
import Testing

@testable import Common
@testable import Renderer

@Test func aThirtyMinuteTimerFadesOverItsLastTenMinutes() {
    let timer = SleepTimer(minutes: 30, start: 0)
    #expect(timer.fade(at: 1200) == 0)
    #expect(abs(timer.fade(at: 1500) - 0.5) < 1e-9)
    #expect(timer.fade(at: 1800) == 1)
}

@Test func aFifteenMinuteTimerStartsItsFadeAfterSevenAndAHalfMinutes() {
    let timer = SleepTimer(minutes: 15, start: 100)
    #expect(timer.fade(at: 100 + 450) == 0)
    #expect(timer.fade(at: 100 + 451) > 0)
    #expect(abs(timer.fade(at: 100 + 675) - 0.5) < 1e-9)
    #expect(timer.fade(at: 100 + 900) == 1)
}

@Test func theFadeRisesInAStraightLineWithNoStep() {
    let timer = SleepTimer(minutes: 15, start: 0)
    let fades = stride(from: 0.0, through: 900, by: 0.1).map { timer.fade(at: $0) }
    let steps = zip(fades, fades.dropFirst()).map { $1 - $0 }
    #expect(steps.allSatisfy { $0 >= 0 && $0 <= 0.1 / 450 + 1e-12 })
}

/// The renderer's clock stands still while the Scene is paused (see the test below), so the timer reads the same
/// time before and after the pause.
@Test func whenTenMinutesAreLeftAPauseOfFiveMinutesKeepsTenMinutesLeft() {
    let timer = SleepTimer(minutes: 30, start: 0)
    let pausedAt = 1200.0
    #expect(timer.minutesLeft(at: pausedAt) == 10)
    // Five minutes pass on the wall clock and none on the renderer's clock; then the Scene plays one second.
    #expect(timer.secondsLeft(at: pausedAt) == 600)
    #expect(timer.secondsLeft(at: pausedAt + 1) == 599)
}

@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func pausingStopsTheTimerOnTheRenderersClockAndPlayingContinuesIt() async throws {
    let player = try await forestPlayer()
    await player.setOverallVolume(0)
    await player.setTimer(minutes: 30)
    try await player.play()
    try await Task.sleep(for: .seconds(1))
    await player.pause()
    // The pause fade lasts 1 s, then the engine pauses.
    try await Task.sleep(for: .seconds(1.5))
    let left = try await secondsLeft(player)
    try await Task.sleep(for: .seconds(2))
    #expect(try await secondsLeft(player) == left)

    try await player.play()
    try await Task.sleep(for: .seconds(1))
    let after = try await secondsLeft(player)
    #expect(left - after > 0.5 && left - after < 2)
    await player.stop()
}

private func secondsLeft(_ player: ScenePlayer) async throws -> Double {
    let timer = try #require(await player.timer)
    return timer.secondsLeft(at: await player.renderer.time)
}

@MainActor
@Test(.needsRecordings, .enabled(if: hasAudioOutput, "Needs an audio output device"))
func whenTheTimerEndsTheScenePausesAndThePlayButtonFollows() async throws {
    let player = try await forestPlayer()
    let model = PlayerModel(player: player)
    model.setOverallVolume(0)
    model.play()
    try await Task.sleep(for: .seconds(0.5))
    // A 15-minute timer with one second left.
    let now = await player.renderer.time
    await player.setTimer(SleepTimer(minutes: 15, start: now - 899))
    let deadline = ContinuousClock.now + .seconds(4)
    while model.playing, ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(50)) }

    #expect(!model.playing)
    #expect(model.snapshot.timerEnded)
    #expect(model.snapshot.timerMinutesLeft == nil)
    #expect(await !player.renderer.playing)
    await model.stop()
}
