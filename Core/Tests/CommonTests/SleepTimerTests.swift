import Foundation
import TestSupport
import Testing

@testable import Common

@Test func theTimerOffersFifteenThirtyFortyFiveSixtyAndNinetyMinutes() {
    #expect(SleepTimer.presets == [15, 30, 45, 60, 90])
}

@Test func theTimerCountsDownInWholeMinutesRoundedUpAndEndsAtItsLength() {
    let timer = SleepTimer(minutes: 30, start: 10)
    #expect(timer.minutesLeft(at: 10) == 30)
    #expect(timer.minutesLeft(at: 11) == 30)
    #expect(timer.minutesLeft(at: 70) == 29)
    #expect(timer.minutesLeft(at: 71) == 29)
    #expect(!timer.isOver(at: 1809.9))
    #expect(timer.isOver(at: 1810))
    #expect(timer.secondsLeft(at: 2000) == 0)
}

@Test func sleepStartsFortyFiveMinutesWithoutASavedChoiceAndTheSavedChoiceAfter() {
    #expect(SleepTimer.sleepStart(savedChoice: nil) == 45)
    #expect(SleepTimer.sleepStart(savedChoice: 90) == 90)
    #expect(SleepTimer.sleepStart(savedChoice: 0) == nil)
}

/// An empty defaults suite for one test. The test removes it at its end.
private func emptyDefaults(_ suite: String) throws -> UserDefaults {
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

@MainActor
@Test func theSleepTimerChoiceIsNilUntilSetAndKeepsItsValueAndOff() throws {
    let suite = "SleepTimerTests.setting"
    let defaults = try emptyDefaults(suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    let settings = PlaybackSettings(defaults: defaults)
    #expect(settings.sleepTimerMinutes == nil)
    settings.sleepTimerMinutes = 60
    #expect(PlaybackSettings(defaults: defaults).sleepTimerMinutes == 60)
    settings.sleepTimerMinutes = 0
    #expect(PlaybackSettings(defaults: defaults).sleepTimerMinutes == 0)
}

@MainActor
@Test(.needsRecordings) func theFirstSleepSessionRunsAFortyFiveMinuteTimer() async throws {
    let suite = "SleepTimerTests.first"
    let defaults = try emptyDefaults(suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = PlaybackSettings(defaults: defaults)

    let model = PlayerModel(player: try await forestPlayer(), settings: settings)
    #expect(model.snapshot.timerMinutesLeft == nil)
    model.setPurpose(.sleep)
    #expect(model.snapshot.timerMinutesLeft == 45)
    // Picking Sleep saves no choice; only the listener's own pick does.
    #expect(settings.sleepTimerMinutes == nil)
    await model.stop()
}

@MainActor
@Test(.needsRecordings) func theNextSleepSessionStartsTheTimerTheListenerPickedWithSleep() async throws {
    let suite = "SleepTimerTests.remembered"
    let defaults = try emptyDefaults(suite)
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = PlaybackSettings(defaults: defaults)

    let first = PlayerModel(player: try await forestPlayer(), settings: settings)
    first.setTimer(minutes: 15)
    // A pick with Relax is not the Sleep choice.
    #expect(settings.sleepTimerMinutes == nil)
    first.setPurpose(.sleep)
    // A timer runs already, so Sleep keeps it.
    #expect(first.snapshot.timerMinutesLeft == 15)
    first.setTimer(minutes: 90)
    #expect(settings.sleepTimerMinutes == 90)
    await first.stop()

    let second = PlayerModel(player: try await forestPlayer(), settings: settings)
    second.setPurpose(.sleep)
    #expect(second.snapshot.timerMinutesLeft == 90)
    second.setTimer(minutes: nil)
    #expect(settings.sleepTimerMinutes == 0)
    #expect(second.snapshot.timerMinutesLeft == nil)
    await second.stop()

    let third = PlayerModel(player: try await forestPlayer(), settings: settings)
    third.setPurpose(.sleep)
    #expect(third.snapshot.timerMinutesLeft == nil)
    await third.stop()
}

@MainActor
@Test(.needsRecordings) func homeStartingASceneWithSleepOnItsRestoredSleepRunsTheSleepTimer() async throws {
    let suite = "SleepTimerTests.restored"
    let defaults = try emptyDefaults(suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    let model = PlayerModel(player: try await forestPlayer(), settings: PlaybackSettings(defaults: defaults))
    await model.restore(SceneChanges(values: [:], purpose: .sleep))
    // A restore alone starts no timer.
    #expect(model.snapshot.timerMinutesLeft == nil)
    model.begin(with: .sleep)
    #expect(model.purpose == .sleep)
    #expect(model.snapshot.timerMinutesLeft == 45)
    await model.stop()
}

@MainActor
@Test(.needsRecordings) func homeStartingASceneWithRelaxOnItsRestoredSleepRunsNoTimer() async throws {
    let suite = "SleepTimerTests.relax"
    let defaults = try emptyDefaults(suite)
    defer { defaults.removePersistentDomain(forName: suite) }

    let model = PlayerModel(player: try await forestPlayer(), settings: PlaybackSettings(defaults: defaults))
    await model.restore(SceneChanges(values: [:], purpose: .sleep))
    model.begin(with: .relax)
    #expect(model.purpose == .relax)
    #expect(model.snapshot.timerMinutesLeft == nil)
    await model.stop()
}
