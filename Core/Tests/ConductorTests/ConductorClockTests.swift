import Testing

@testable import Conductor

@Test func sameSeedGivesSameCommands() {
    var first = conductor(seed: 42)
    var second = conductor(seed: 42)
    let commands = first.run(to: 600)
    #expect(commands.plays.count > 10)
    #expect(commands == second.run(to: 600))
}

@Test func differentSeedGivesDifferentCommands() {
    var first = conductor(seed: 1)
    var second = conductor(seed: 2)
    #expect(first.run(to: 600) != second.run(to: 600))
}

@Test func firstTickSetsLevelsAndStartsTheBed() {
    var conductor = conductor()
    let commands = conductor.advance(to: 0)
    // Gusts at the middle put the wind's lull 6 dB below its Volume level.
    #expect(commands.levels(of: "wind") == [0.55 * 0.55 * 1.6 * SceneConductor<SeededGenerator>.gain(db: -6)])
    #expect(commands.levels(of: "birds") == [0.6 * 0.6])
    let fade = commands.crossfades
    #expect(fade.count == 1)
    #expect(fade.first?.element == "wind")
    #expect(fade.first?.time == 0)
}

@Test func eventsAreScheduledAtMostThreeHundredMillisecondsAhead() {
    var conductor = conductor()
    for tick in 0...6000 {
        let now = Double(tick) / 10
        for play in conductor.advance(to: now).plays {
            #expect(play.time >= now && play.time < now + 0.3)
        }
    }
}

@Test func ticksDoNotDependOnHowOftenTheClockIsRead() {
    var steady = conductor()
    var uneven = conductor()
    let expected = steady.run(to: 60)
    let readings = [0.05, 0.37, 1.2, 1.21, 7.93, 20, 33.3, 59.99, 60]
    #expect(readings.flatMap { uneven.advance(to: $0) } == expected)
}
