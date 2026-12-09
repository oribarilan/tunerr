import Foundation
import Testing

@testable import Conductor

/// The largest level step per tick that the slow random movement makes: from one limit to the other, ±2.5 dB, in the
/// shortest move time.
private let movementStepDb =
    2 * 2.5 / LevelMove.seconds.lowerBound * SceneConductor<SeededGenerator>.tickSeconds

private func db(_ ratio: Double) -> Double { 20 * log10(ratio) }

extension SceneConductor {
    /// Runs every tick up to `end` with the fade the timer sends: 0 until `fadeStart`, then a straight line to 1 over
    /// `fadeSeconds`. Returns the Commands of each tick.
    mutating func runTimerFade(from fadeStart: Double, over fadeSeconds: Double, to end: Double) -> [[Command]] {
        (0...Int((end * 10).rounded())).map { tick in
            let time = Double(tick) / 10
            timerFade = min(max((time - fadeStart) / fadeSeconds, 0), 1)
            return advance(to: time)
        }
    }
}

@Test func theTimerFadeLowersEachLevelFortyDecibelsWithNoStepLargerThanTheLevelMovement() {
    var conductor = conductor()
    conductor.levelMovementDb = 0
    conductor.controls["wind"]?.set(.swell, to: 0)
    let ticks = conductor.runTimerFade(from: 60, over: 600, to: 700)

    for element in ["wind", "birds"] {
        var level = 0.0
        let levels = ticks.map { commands in
            level = commands.levels(of: element).last ?? level
            return level
        }
        let steps = zip(levels, levels.dropFirst()).map { db($1 / $0) }
        #expect(steps.allSatisfy { abs($0) <= movementStepDb }, "\(element)")
        #expect(steps.allSatisfy { $0 <= 1e-9 }, "\(element) rises")
        #expect(abs(db(levels.last! / levels[590]) + SceneConductor<SeededGenerator>.timerFadeDb) < 0.01, "\(element)")
    }
}

@Test func theTimerFadePlaysFewerEventsAndNoneAtItsEnd() {
    var counts = [0, 0, 0, 0]
    for seed in UInt64(1)...5 {
        var conductor = conductor(seed: seed)
        let ticks = conductor.runTimerFade(from: 60, over: 600, to: 900)
        for (tick, commands) in ticks.enumerated() {
            let time = Double(tick) / 10
            let birds = commands.plays.filter { $0.element == "birds" }.count
            switch time {
            case 60..<260: counts[0] += birds
            case 260..<460: counts[1] += birds
            case 460..<660: counts[2] += birds
            case 661...: counts[3] += birds
            default: break
            }
        }
    }
    #expect(counts[0] > 40)
    #expect(counts[0] > counts[1] && counts[1] > counts[2])
    #expect(counts[3] == 0)
}

@Test func theTimerFadeWeakensTheSwells() {
    var conductor = conductor()
    _ = conductor.advance(to: 0)
    let wind = conductor.scene.elements[0]
    let before = conductor.elementEffect(on: wind).swell
    conductor.timerFade = 0.75
    _ = conductor.advance(to: 0.1)
    #expect(abs(conductor.elementEffect(on: wind).swell - before * 0.25) < 1e-9)
}

@Test func turningTheTimerOffDuringTheFadeEasesTheSceneBackOverFiveSeconds() {
    var conductor = conductor()
    _ = conductor.runTimerFade(from: 0, over: 60, to: 60)
    #expect(conductor.appliedTimerFade == 1)
    conductor.timerFade = 0
    _ = conductor.run(from: 60.1, to: 62.5)
    #expect(abs(conductor.appliedTimerFade - 0.5) < 0.03)
    _ = conductor.run(from: 62.6, to: 65.1)
    #expect(conductor.appliedTimerFade == 0)
}
