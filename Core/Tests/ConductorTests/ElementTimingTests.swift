import Foundation
import Testing

@testable import Conductor

/// The test Scene with the birds' timing changed, and spells off so that the rate stays even.
private func birds(_ change: (inout RandomTiming) -> Void) -> Scene {
    var scene = testScene()
    scene.elements[1].movement.spells = false
    guard case .random(var timing) = scene.elements[1].timing else { preconditionFailure("The birds play at random") }
    change(&timing)
    scene.elements[1].timing = .random(timing)
    return scene
}

/// The seconds between the starts of one event and the next.
private func gaps(_ plays: [EventPlay]) -> [Double] {
    zip(plays, plays.dropFirst()).map { $1.time - $0.time }
}

@Test func noTwoEventsStartCloserThanTheElementsMinimumGapWhenTheRateRisesDuringAPause() {
    // As the prototype's thunder: a 20 s minimum gap. Each event plays at 6 per minute, where the minimum gap is longer
    // than most pauses, and 1 s later the Amount jumps to 30 per minute. Spells stay on and move the rate too.
    var scene = birds { $0.minGap = 20 }
    scene.elements[1].movement.spells = true
    var conductor = conductor(scene: scene)
    let sixPerMinute = log(12.0) / log(60.0)
    var plays: [EventPlay] = []
    for tick in 0...36000 {
        let time = Double(tick) / 10
        let new = conductor.advance(to: time).plays
        plays += new
        if !new.isEmpty {
            conductor.controls["birds"]?.set(.amount, to: sixPerMinute)
        } else if let last = plays.last, time >= last.time + 1 {
            conductor.controls["birds"]?.set(.amount, to: 1)
        }
    }

    #expect(plays.count > 100)
    #expect(gaps(plays).allSatisfy { $0 >= 20 - 1e-9 })
}

@Test func anAnswerComesTheElementsOwnAnswerGapAfterTheRunEnds() {
    // Every event that is not an answer gets one, so the plays take turns.
    let scene = birds {
        $0.runChance = 0
        $0.answerChance = 1
        $0.answerGap = 2...5
        $0.answerNote = "An answer from the {side}"
    }
    var conductor = conductor(scene: scene)
    let commands = conductor.run(to: 1200)
    let plays = commands.plays
    let answerTimes = Set(commands.reports.filter { $0.line.hasPrefix("An answer") }.map(\.time))

    #expect(answerTimes.count > 20)
    for (previous, answer) in zip(plays, plays.dropFirst()) where answerTimes.contains(answer.time) {
        #expect((2 - 1e-9...5 + 1e-9).contains(answer.time - previous.end))
    }
}

@Test func aRegularElementKeepsMostOfEachPauseAtTheMean() {
    // 6 events per minute: a mean pause of 10 s.
    let amount = log(12.0) / log(60.0)
    func pauses(regularity: Double) -> [Double] {
        let scene = birds {
            $0.runChance = 0
            $0.regularity = regularity
        }
        var conductor = conductor(scene: scene)
        conductor.controls["birds"]?.set(.amount, to: amount)
        return gaps(conductor.run(to: 1200).plays)
    }
    let steady = pauses(regularity: 0.9)
    let random = pauses(regularity: 0)

    #expect(steady.count > 80)
    // With 0.9, nine tenths of each pause is the 10 s mean, and the mean stays.
    #expect(steady.allSatisfy { $0 >= 9 - 1e-6 })
    #expect(abs(steady.reduce(0, +) / Double(steady.count) - 10) < 1)
    #expect(random.contains { $0 < 5 })
}

@Test func anElementsPitchSpreadSetsHowFarItsEventsPlayOffPitchAndEachPurposeNarrowsIt() {
    var scene = testScene()
    scene.elements[1].sound.pitchSpread = 0.1
    var relax = conductor(scene: scene)
    var focus = conductor(scene: scene, purpose: .focus)
    let relaxRates = relax.run(to: 1200).plays.map(\.rate)
    let focusRates = focus.run(to: 1200).plays.map(\.rate)

    #expect(relaxRates.allSatisfy { (0.9...1.1).contains($0) })
    #expect(relaxRates.contains { $0 < 0.95 } && relaxRates.contains { $0 > 1.05 })
    // Focus keeps a third of the Relax spread, as it does for the default.
    #expect(focusRates.allSatisfy { abs($0 - 1) <= 0.1 / 3 + 1e-9 })
    #expect(focusRates.contains { abs($0 - 1) > 0.02 })
}
