import Foundation
import Testing

@testable import Conductor

/// The test Scene with a woodpecker: a copy of the birds that calls less often.
private func sceneWithWoodpecker(_ reactions: [Reaction]) -> Scene {
    var scene = testScene()
    var woodpecker = scene.elements[1]
    woodpecker.id = "woodpecker"
    woodpecker.controls.amount?.initial = 0.3
    scene.elements.append(woodpecker)
    scene.reactions = reactions
    return scene
}

@Test func afterAHushTheBirdsReturnToTheirNormalCalls() {
    let hush = Reaction(cue: .event, source: "woodpecker", effect: .hush, target: "birds", after: 1.5...4.5)
    var conductor = conductor(scene: sceneWithWoodpecker([hush]))
    conductor.controls["birds"]?.set(.amount, to: 1)
    let plays = conductor.run(to: 1800).plays
    let woodpecker = plays.filter { $0.element == "woodpecker" }
    let birds = plays.filter { $0.element == "birds" }.map(\.time)

    // Calls already scheduled can play up to 300 ms after the cue. None starts after that until 1.5 s past its end.
    for call in woodpecker {
        #expect(!birds.contains { $0 >= call.time + 0.3 && $0 < call.end + 1.5 })
    }
    // After a woodpecker call with no other call close behind it, the birds start again 1.5 to 4.5 s after its end.
    let alone = woodpecker.filter { call in
        call.time < 1790 && !woodpecker.contains { $0.time > call.time && $0.time < call.end + 5 }
    }
    let returns = alone.compactMap { call in birds.first { $0 >= call.time + 0.3 }.map { $0 - call.end } }
    #expect(alone.count > 10)
    #expect(returns.count == alone.count)
    #expect(Double(returns.filter { (1.5...4.5).contains($0) }.count) >= 0.9 * Double(returns.count))
}

@Test func afterABoostTheLevelReturnsToNormal() {
    let boost = Reaction(cue: .event, source: "birds", effect: .boost(db: 6, release: 2), target: "wind")
    var conductor = conductor(scene: sceneWithWoodpecker([boost]))
    conductor.levelMovementDb = 0
    conductor.controls["wind"]?.set(.swell, to: 0)
    conductor.controls["woodpecker"]?.set(.volume, to: 0)
    conductor.controls["birds"]?.set(.amount, to: 0.3)
    let normal = 0.55 * 0.55 * 1.6
    var levels: [Double] = []
    var plays: [EventPlay] = []
    for tick in 0...36000 {
        let commands = conductor.advance(to: Double(tick) / 10)
        levels.append(commands.levels(of: "wind").last ?? levels.last ?? 0)
        plays += commands.plays
    }

    let alone = plays.filter { call in !plays.contains { $0.time > call.time && $0.time < call.end + 3 } }
    #expect(alone.count > 20)
    for call in alone {
        let held = Int(((call.time + 0.3) * 10).rounded(.up))
        let releasing = Int(((call.end + 1) * 10).rounded(.up))
        let over = Int(((call.end + 2) * 10).rounded(.up))
        #expect(abs(levels[held] - normal * SceneConductor<SeededGenerator>.gain(db: 6)) < 1e-9)
        // Halfway through the 2 s release, the boost is down to about half.
        let releasingDb = 20 * log10(levels[releasing] / normal)
        #expect(releasingDb > 2.5 && releasingDb < 3)
        #expect(levels[over] == normal)
    }
}

@Test func aReactionReportsItsLineWhenItsCueIsStrongEnough() {
    let hush = Reaction(
        cue: .event, source: "woodpecker", minStrength: 0.6, effect: .hush, target: "birds",
        note: "The woodpecker hushes the birds")
    var conductor = conductor(scene: sceneWithWoodpecker([hush]))
    conductor.controls["woodpecker"]?.set(.amount, to: 0.6)
    // Distances of 0.175 to 0.625 give strengths on both sides of 0.6.
    conductor.controls["woodpecker"]?.set(.distance, to: 0.4)
    let commands = conductor.run(to: 1200)
    let calls = commands.plays.filter { $0.element == "woodpecker" }
    let strong = calls.filter { 1 - $0.distance >= 0.6 }

    #expect(strong.count > 10 && strong.count < calls.count)
    #expect(commands.reports.map(\.line).allSatisfy { $0 == "The woodpecker hushes the birds" })
    #expect(commands.reports.map(\.time) == strong.map(\.time))
}

@Test func aTriggerReactionReportsItsLineWhenTheTriggeredEventPlays() {
    let trigger = Reaction(
        cue: .event, source: "woodpecker", effect: .trigger, target: "birds", after: 0.3...1.8,
        note: "A bird calls back")
    var conductor = conductor(scene: sceneWithWoodpecker([trigger]))
    let commands = conductor.run(to: 1200)
    let calls = commands.plays.filter { $0.element == "woodpecker" }
    let birdTimes = Set(commands.plays.filter { $0.element == "birds" }.map(\.time))

    #expect(commands.reports.count > 10)
    for report in commands.reports {
        #expect(report.line == "A bird calls back")
        #expect(birdTimes.contains(report.time))
        #expect(calls.contains { (0.3 - 1e-9...1.8 + 1e-9).contains(report.time - $0.end) })
    }
}

@Test func aReactionThatWatchesTheGrinderDoesNotFireWhenTheSteamPlays() {
    var scene = testScene()
    scene.elements[1].id = "espresso"
    scene.elements[1].sound.variants.removeLast()
    let grinder = 0
    scene.reactions = [
        Reaction(
            cue: .event, source: "espresso", variant: grinder, effect: .boost(db: 3, release: 1), target: "wind",
            note: "The grinder runs")
    ]
    var conductor = conductor(scene: scene)
    conductor.controls["espresso"]?.set(.amount, to: 0.8)
    let commands = conductor.run(to: 1200)
    let plays = commands.plays

    #expect(plays.contains { $0.variant == grinder } && plays.contains { $0.variant != grinder })
    #expect(commands.reports.map(\.time) == plays.filter { $0.variant == grinder }.map(\.time))
}

@Test func aTriggerReactionPlaysItsTargetOnceWithNoRunAfterIt() {
    let trigger = Reaction(
        cue: .event, source: "woodpecker", effect: .trigger, target: "birds", after: 0.3...1.8, note: "A bird calls")
    var scene = sceneWithWoodpecker([trigger])
    // Birds that call rarely, and in long runs when they call on their own.
    scene.elements[1].timing = .random(RandomTiming(runChance: 0.9))
    var conductor = conductor(scene: scene)
    conductor.controls["birds"]?.set(.amount, to: 0)
    let commands = conductor.run(to: 1800)
    let birds = commands.plays.filter { $0.element == "birds" }
    let triggered = commands.reports.map(\.time)
    // A run's next call comes within its longest clip of 4 s and its longest run gap of 3.4 s.
    let followed = triggered.filter { time in
        birds.contains { $0.time > time && $0.time < time + 8 && !triggered.contains($0.time) }
    }

    #expect(triggered.count > 20)
    #expect(Double(followed.count) < 0.1 * Double(triggered.count))
}

@Test func aTriggerWithATimeBelowZeroPlaysItsTargetBeforeTheCueEndsButNeverInThePast() {
    // As the pebbles that roll while a wave falls back.
    let trigger = Reaction(
        cue: .event, source: "woodpecker", effect: .trigger, target: "birds", after: -3 ... -1, note: "Early")
    var conductor = conductor(scene: sceneWithWoodpecker([trigger]))
    var calls: [EventPlay] = []
    var triggered: [(time: Double, tick: Double)] = []
    for tick in 0...12000 {
        let commands = conductor.advance(to: Double(tick) / 10)
        calls += commands.plays.filter { $0.element == "woodpecker" }
        triggered += commands.reports.map { ($0.time, Double(tick) / 10) }
    }

    #expect(triggered.count > 10)
    for play in triggered {
        // The tick hands the event out at least 0.2 s before it starts, so the renderer still plays it.
        #expect(play.time >= play.tick + 0.2 - 1e-9, "\(play)")
        // At the latest 1 s before the cue ends, or one lookahead after a short cue starts.
        #expect(
            calls.contains { play.time >= $0.time && play.time <= max($0.end - 1, $0.time + 0.3) + 1e-9 },
            "\(play.time)")
    }
}
