import Testing

@testable import PlayerLayout

@Test func withATimerTheMenuBarShowsTheMinutesAndVoiceOverReadsThem() {
    #expect(MenuBarText.timer(minutes: 24) == "24 min")
    #expect(
        MenuBarText.label(scene: "Campfire", playing: true, timerMinutes: 24)
            == "Tunerr, Campfire, playing, timer 24 minutes")
}

@Test func withoutATimerTheMenuBarShowsNoTimeAndVoiceOverReadsTheState() {
    #expect(MenuBarText.timer(minutes: nil) == nil)
    #expect(MenuBarText.label(scene: "Forest", playing: false, timerMinutes: nil) == "Tunerr, Forest, paused")
    #expect(MenuBarText.label(scene: nil, playing: false, timerMinutes: nil) == "Tunerr, paused")
    #expect(
        MenuBarText.label(scene: "Forest", playing: true, timerMinutes: 1) == "Tunerr, Forest, playing, timer 1 minute")
}
