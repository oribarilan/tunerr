import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

extension EventPlay {
    /// When the clip ends, with its duration in the Scene.
    func end(in scene: Scene) -> Double {
        time + scene.element(element).sound.variants[variant].clips[clip].duration / rate
    }
}

@Test(.needsRecordings) func duringAStrongGustNoBirdCallStartsAndTheBirdsStartAgainAfterItFades() throws {
    let scene = try forest()
    var conductor = forestConductor(scene: scene)
    let (commands, gusts) = conductor.run(to: 3 * 3600)
    let birds = commands.plays(of: "birds").map(\.time)
    let woodpecker = commands.plays(of: "woodpecker").map(\.time)
    let hushes = commands.reports.filter { $0.line == "A strong gust: the birds go quiet" }.map(\.time)
    let strong = gusts.filter { hushes.contains($0.start) }
    #expect(strong.count == hushes.count)
    // Without another strong gust before the birds would be back, and not at the end of the run.
    let alone = strong.filter { gust in
        gust.end < 3 * 3600 - 10 && !strong.contains { $0.start > gust.start && $0.start < gust.end + 4.5 }
    }
    #expect(alone.count > 100)

    for gust in alone {
        // The lookahead does not let a call that was already scheduled start in the gust.
        #expect(!birds.contains { (gust.start...gust.end + 1.5).contains($0) })
        let back = try #require(birds.first { $0 > gust.start })
        #expect((gust.end + 1.5...gust.end + 4.5).contains(back))
    }
    // The woodpecker often calls once in the quiet, before the birds return. Its line comes with the call.
    let lines = commands.reports.filter { $0.line == "The woodpecker starts up in the stillness" }.map(\.time)
    let calls = alone.compactMap { gust in
        lines.first { (gust.end + 0.3 - 1e-9...gust.end + 1.8 + 1e-9).contains($0) }.map { (gust, $0) }
    }
    #expect((0.45...0.75).contains(Double(calls.count) / Double(alone.count)))
    #expect(calls.allSatisfy { woodpecker.contains($1) })
    let beforeBirds = calls.filter { gust, call in call < birds.first { $0 > gust.start }! }
    #expect(Double(beforeBirds.count) >= 0.9 * Double(calls.count))
}

@Test(.needsRecordings) func whenABirdOnTheLeftFinishesARunABirdOfTheSameVariantAnswersFromTheRight() throws {
    let scene = try forest()
    var conductor = forestConductor(scene: scene)
    let commands = conductor.run(to: 2 * 3600).commands
    let birds = commands.plays(of: "birds")
    let answers = commands.reports.filter { $0.line.hasPrefix("Another bird answers from the ") }
    #expect(answers.count > 50)

    var fromTheLeft = 0
    for line in answers {
        let index = try #require(birds.firstIndex { $0.time == line.time })
        let (run, answer) = (birds[index - 1], birds[index])
        #expect(answer.variant == run.variant)
        #expect((0.6 - 1e-9...2 + 1e-9).contains(answer.time - run.end(in: scene)))
        // The other side, far enough from the centre to hear it, and the line names that side.
        #expect(answer.pan * run.pan <= 0 && abs(answer.pan) >= 0.25)
        #expect(line.line == "Another bird answers from the \(answer.pan < 0 ? "left" : "right")")
        if run.pan < 0 {
            fromTheLeft += 1
            #expect(line.line == "Another bird answers from the right")
        }
    }
    #expect(fromTheLeft > 10)
}

@Test(.needsRecordings) func withRunsAndAnswersTheBirdsKeepTheRateTheirAmountSets() throws {
    var scene = try forest()
    // No Dials, spells or Reactions, so only the Amount sets the rate.
    for index in scene.elements.indices {
        scene.elements[index].responses = [:]
        scene.elements[index].movement.spells = false
    }
    scene.reactions = []
    var conductor = forestConductor(scene: scene)
    let hours = 5.0
    let perMinute = Double(conductor.run(to: hours * 3600).commands.plays(of: "birds").count) / (hours * 60)
    let amount = SceneConductor<SeededGenerator>.eventsPerMinute(amount: conductor.controls["birds"]![.amount]!)

    // The answers would add about 13% without the pause calibration.
    #expect(abs(perMinute / amount - 1) < 0.06)
}
