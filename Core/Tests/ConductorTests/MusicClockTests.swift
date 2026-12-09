import Testing

@testable import Conductor

@Test func stepsAt80BPMAreSixteenthsWithSwingOnOddSteps() {
    let clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.5, startTime: 10)
    #expect(clock.stepSeconds == 0.1875)
    #expect(clock.time(ofStep: 0) == 10)
    #expect(abs(clock.time(ofStep: 1) - (10 + 0.1875 + 0.5 * 0.1875 * 0.66)) < 1e-9)
    #expect(abs(clock.time(ofStep: 2) - 10.375) < 1e-9)
    #expect(abs(clock.time(ofStep: 16) - 13) < 1e-9)
}

@Test func aTempoChangeWaitsForTheNextBarLine() {
    var clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0, startTime: 0)
    clock.advance(to: 1)
    let inBar = clock.time(ofStep: 8)
    clock.setTempo(90)
    clock.setTempo(70)
    #expect(clock.time(ofStep: 8) == inBar)
    #expect(abs(clock.time(ofStep: 16) - 3) < 1e-9)
    #expect(abs(clock.time(ofStep: 17) - (3 + 60.0 / 70 / 4)) < 1e-9)
    clock.advance(to: 3.01)
    #expect(clock.bar == 1)
    #expect(clock.bpm == 70)
}

@Test func stepTimesNeverGoBackwardsAcrossTempoChanges() {
    var clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 1.0, startTime: 0)
    let tempos: [Double] = [90, 70, 85, 60, 95, 75, 80, 65]
    var now = 0.0

    func expectIncreasing() {
        var previous = -Double.infinity
        for step in clock.bar * 16..<(clock.bar + 2) * 16 {
            let time = clock.time(ofStep: step)
            #expect(time > previous)
            previous = time
        }
    }

    for tempo in tempos {
        clock.setTempo(tempo)
        expectIncreasing()
        now += clock.barSeconds
        clock.advance(to: now)
        expectIncreasing()
    }
}

@Test func stepAtOrAfterFindsTheFirstStepNotBeforeATime() {
    let clock = MusicClock(bpm: 80, stepsPerBeat: 4, beatsPerBar: 4, swing: 0.5, startTime: 10)
    #expect(clock.step(atOrAfter: 10) == 0)
    #expect(clock.step(atOrAfter: 10.01) == 1)
    #expect(clock.step(atOrAfter: clock.time(ofStep: 5)) == 5)
    #expect(clock.step(atOrAfter: 13.01) == 17)
}
