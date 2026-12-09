import Foundation
import Testing

@testable import Conductor

/// The Amount value that gives 6 events per minute: 0.5 * 60^amount = 6.
private let sixPerMinute = log(12.0) / log(60.0)

@Test func amountOfSixPerMinutePlaysThirtyToNinetyEventsInTenMinutes() {
    // Spells off: the scenario asks for the rate of the Amount alone.
    var scene = testScene()
    scene.elements[1].movement.spells = false
    let counts = (UInt64(1)...10).map { seed in
        var conductor = conductor(seed: seed, scene: scene)
        conductor.controls["birds"]?.set(.amount, to: sixPerMinute)
        return conductor.run(to: 600).plays.count
    }
    for count in counts { #expect((30...90).contains(count)) }
    // The pause after a run makes up for the run, so the mean stays near 60.
    let mean = Double(counts.reduce(0, +)) / Double(counts.count)
    #expect((48...72).contains(mean))
}

@Test func everyEventInARunHasTheSameVariantSideAndDistance() {
    var conductor = conductor()
    let plays = conductor.run(to: 1200).plays
    let runs = runsBySide(plays)
    let clips = testScene().elements[1].sound.variants.map { $0.clips.map(\.duration) }

    for run in runs {
        #expect(Set(run.map(\.variant)).count == 1)
        #expect(Set(run.map(\.distance)).count == 1)
        // The next event of a run comes 0.4 to 3.4 s after the clip ends.
        for (previous, next) in zip(run, run.dropFirst()) {
            let clipEnd = previous.time + clips[previous.variant][previous.clip] / previous.rate
            #expect((0.4 - 1e-9...3.4 + 1e-9).contains(next.time - clipEnd))
        }
    }
    // Each run draws its own side, so no two runs share one.
    #expect(Set(runs.map { $0[0].pan }).count == runs.count)
    // With a run chance of 0.55, a run has 1 / 0.45, about 2.2 events on average.
    let meanLength = Double(plays.count) / Double(runs.count)
    #expect((1.8...2.7).contains(meanLength))
}

@Test func eachRunGetsANewSideAndADistanceSpreadAroundTheDistanceControl() {
    var conductor = conductor()
    conductor.controls["birds"]?.set(.distance, to: 0.5)
    let runs = runsBySide(conductor.run(to: 1200).plays)
    let pans = runs.map { $0[0].pan }

    #expect(runs.count > 30)
    #expect(pans.allSatisfy { (-0.8...0.8).contains($0) })
    #expect(pans.contains { $0 < -0.4 } && pans.contains { $0 > 0.4 })
    // A spread of 0.45 puts each run within 0.225 of the Distance control.
    let distances = runs.map { $0[0].distance }
    #expect(distances.allSatisfy { (0.275...0.725).contains($0) })
    #expect(Set(distances).count == runs.count)
}

@Test func movingTheDistanceControlRightPlaysNewEventsFarther() {
    var conductor = conductor()
    conductor.controls["birds"]?.set(.distance, to: 0.1)
    let near = conductor.run(to: 600).plays
    conductor.controls["birds"]?.set(.distance, to: 0.9)
    // Leave a minute for the run that was playing to end.
    _ = conductor.run(from: 600.1, to: 660)
    let far = conductor.run(from: 660.1, to: 1260).plays

    #expect(!near.isEmpty && !far.isEmpty)
    #expect(near.allSatisfy { $0.distance <= 0.325 })
    #expect(far.allSatisfy { $0.distance >= 0.675 })
}

@Test func eventsOfTheSameClipDifferInPitchAndLevelWithinTheLimits() throws {
    var conductor = conductor()
    let plays = conductor.run(to: 600).plays

    for play in plays {
        #expect((0.97...1.03).contains(play.rate))
        #expect((-1.5 - 1e-9...1.5 + 1e-9).contains(20 * log10(play.level)))
    }
    let sameClip = plays.filter { $0.variant == plays[0].variant && $0.clip == plays[0].clip }
    try #require(sameClip.count >= 2)
    #expect(sameClip[0].rate != sameClip[1].rate)
    #expect(sameClip[0].level != sameClip[1].level)
}

@Test func quietAndBusySpellsChangeTheEventRateOverTenMinutes() {
    let withSpells = meanBusyToQuietRatio(spells: true)
    let withoutSpells = meanBusyToQuietRatio(spells: false)
    #expect(withSpells >= 2)
    #expect(withoutSpells < 1.8)
}

/// Over 20 seeds, the mean ratio of bird events in the busiest 2-minute window of a 10-minute run to the quietest.
private func meanBusyToQuietRatio(spells: Bool) -> Double {
    var scene = testScene()
    scene.elements[1].movement.spells = spells
    let ratios = (UInt64(1)...20).map { seed in
        var conductor = conductor(seed: seed, scene: scene)
        conductor.controls["birds"]?.set(.amount, to: 0.75)
        let plays = conductor.run(to: 600).plays
        let counts = (0..<5).map { window in plays.filter { Int($0.time / 120) == window }.count }
        return Double(counts.max()!) / Double(max(1, counts.min()!))
    }
    return ratios.reduce(0, +) / Double(ratios.count)
}
