import Foundation
import Testing

@testable import Conductor

/// The Forest-like Scene with a stream bed that fades 3 dB as Sleep settles, and a sharp woodpecker.
private func forestWithStream(woodpecker: Bool = false) -> Scene {
    var scene = forestLikeScene()
    var stream = scene.elements[0]
    stream.id = "stream"
    stream.movement = Movement(spells: false)
    stream.controls = Controls(volume: Control(label: "Volume", initial: 0.25))
    stream.settleFadeDb = 3
    stream.responses = [
        "wind": DialResponse(levelDb: DialPair(atZero: 0, atOne: -1)),
        "activity": DialResponse(levelDb: DialPair(atZero: -1, atOne: 0)),
    ]
    scene.elements.insert(stream, at: 1)
    if woodpecker {
        var bird = scene.elements[2]
        bird.id = "woodpecker"
        bird.sharp = true
        bird.controls.amount?.initial = 0.25
        bird.controls.distance?.initial = 0.6
        scene.elements.append(bird)
    }
    return scene
}

/// The test Scene with a second event Element, the woodpecker, that calls less often.
private func testSceneWithWoodpecker(_ reactions: [Reaction]) -> Scene {
    var scene = testScene()
    var woodpecker = scene.elements[1]
    woodpecker.id = "woodpecker"
    woodpecker.controls.amount?.initial = 0.3
    scene.elements.append(woodpecker)
    scene.reactions = reactions
    return scene
}

private func db(_ ratio: Double) -> Double { 20 * log10(ratio) }

extension SceneConductor {
    /// The level the conductor last sent for the Element.
    func level(of element: String) -> Double {
        elementStates[scene.elements.firstIndex { $0.id == element }!].sentLevel ?? 0
    }

    /// Runs each 100 ms tick from `from` up to `to`. Returns the Commands and the Elements' levels by tick number.
    mutating func record(from: Double = 0, to: Double) -> (commands: [Command], levels: [String: [Int: Double]]) {
        var commands: [Command] = []
        var levels: [String: [Int: Double]] = [:]
        for tick in Int((from * 10).rounded())...Int((to * 10).rounded()) {
            commands += advance(to: Double(tick) / 10)
            for element in scene.elements { levels[element.id, default: [:]][tick] = level(of: element.id) }
        }
        return (commands, levels)
    }
}

/// The tick that holds the time.
private func tick(of time: Double) -> Int { Int((time * 10 + 1e-9).rounded(.down)) }

// MARK: - Sections and the Purpose

@Test(arguments: [
    (Purpose.relax, Set(["calm", "breezy", "lively", "hush"])),
    (.focus, Set(["calm", "breezy"])),
    (.sleep, Set(["calm", "hush"])),
])
func eachPurposeVisitsTheSectionsItAllows(purpose: Purpose, expected: Set<String>) {
    var visited: Set<String> = []
    for seed in UInt64(1)...3 {
        var conductor = conductor(seed: seed, scene: forestLikeScene(), purpose: purpose)
        for tick in 0...36000 {
            _ = conductor.advance(to: Double(tick) / 10)
            visited.insert(conductor.section.id)
        }
    }
    #expect(visited == expected)
}

@Test func withRelaxTheForestStaysCalmForTheFirstThreeMinutes() {
    var firstChanges: [Double] = []
    for seed in UInt64(1)...20 {
        var conductor = conductor(seed: seed, scene: forestLikeScene())
        let reports = conductor.run(to: 600).reports
        firstChanges.append(reports.first?.time ?? .infinity)
    }
    // Sections last 60 to 150 s, so without the hold every start Section would end before 3 minutes.
    // Calm can follow calm, so a first change can come later than 3 minutes.
    #expect(firstChanges.allSatisfy { $0 >= 180 })
    #expect(firstChanges.contains { $0 == 180 })
}

@Test func whenTheUserPicksFocusInTheLivelySectionTheSceneMovesToAnAllowedSection() {
    for seed in UInt64(1)...20 {
        var conductor = conductor(seed: seed, scene: forestLikeScene(start: "lively"))
        _ = conductor.run(to: 60)
        #expect(conductor.section.id == "lively")
        conductor.purpose = .focus
        let reports = conductor.advance(to: 60.1).reports
        #expect(["calm", "breezy"].contains(conductor.section.id))
        #expect(reports.map(\.time) == [60.1])
    }
    // A Scene that starts in a Section the Purpose does not allow leaves it on the first tick.
    var conductor = conductor(scene: forestLikeScene(start: "lively"), purpose: .focus)
    _ = conductor.advance(to: 0)
    #expect(["calm", "breezy"].contains(conductor.section.id))
}

// MARK: - Focus

@Test func afterAChangeToFocusPlaybackContinuesWithTheFocusLimits() {
    let wind = 0.55 * 0.55 * 1.6
    var outsideAtSwitch = 0
    var callsAfterSwitch = 0
    for seed in UInt64(1)...30 {
        var conductor = conductor(seed: seed)
        conductor.controls["wind"]?.set(.swell, to: 0)
        _ = conductor.run(to: 60)
        if abs(db(conductor.level(of: "wind") / wind)) > 1.5 { outsideAtSwitch += 1 }

        conductor.purpose = .focus
        let (commands, levels) = conductor.record(from: 60.1, to: 119.9)
        // The bed keeps playing, and the birds keep calling.
        #expect(commands.crossfades.isEmpty)
        callsAfterSwitch += commands.plays.count
        #expect(commands.plays.allSatisfy { abs($0.rate - 1) <= 0.01 + 1e-12 })
        // A level move that the lower limit cuts heads back inside it within one 4 s move.
        let windDb = levels["wind"]!.filter { $0.key >= 641 }.map { db($0.value / wind) }
        #expect(windDb.allSatisfy { abs($0) <= 1.5 + 1e-9 })
    }
    #expect(callsAfterSwitch > 100)
    #expect(outsideAtSwitch >= 5)
}

@Test func withFocusBirdCallsPeakWithinSixDecibelsOfTheBedsAndKeepTheirPitch() {
    func calls(_ purpose: Purpose) -> (peaksOverBedDb: [Double], pitchRanges: [Double]) {
        var peaks: [Double] = []
        var ranges: [Double] = []
        for seed in UInt64(1)...5 {
            var conductor = conductor(seed: seed, scene: forestWithStream(), purpose: purpose)
            conductor.controls["birds"]?.set(.volume, to: 1)
            conductor.controls["wind"]?.set(.volume, to: 0.3)
            let (commands, levels) = conductor.record(to: 900)
            let birds = commands.plays.filter { $0.element == "birds" && $0.time < 899 }
            for call in birds {
                let tick = tick(of: call.time)
                let bed = (pow(levels["wind"]![tick]!, 2) + pow(levels["stream"]![tick]!, 2)).squareRoot()
                peaks.append(db(levels["birds"]![tick]! * call.level / bed))
            }
            for variant in 0..<3 {
                let rates = birds.filter { $0.variant == variant }.map(\.rate)
                ranges.append(rates.max()! - rates.min()!)
            }
        }
        return (peaks, ranges)
    }
    let focus = calls(.focus)
    #expect(focus.peaksOverBedDb.count > 200)
    #expect(focus.peaksOverBedDb.allSatisfy { $0 <= 6 + 1e-9 })
    #expect(focus.pitchRanges.allSatisfy { $0 <= 0.02 + 1e-12 })
    // The same mix with Relax: the calls go past 6 dB and spread wider in pitch.
    let relax = calls(.relax)
    #expect(relax.peaksOverBedDb.contains { $0 > 8 })
    #expect(relax.pitchRanges.contains { $0 > 0.04 })
}

@Test func withFocusHushReactionsKeepTheirChanceAndReactionsThatMakeAnElementPlayHalve() {
    let strongGust = { (effect: Reaction.Effect, target: String, note: String) in
        Reaction(
            cue: .swell, source: "wind", minStrength: 0.55, effect: effect, target: target, chance: 0.5, note: note)
    }
    var counter = strongGust(.boost(db: 0, release: 0.1), "wind", "Strong gust")
    counter.chance = 1
    let scene = testSceneWithWoodpecker([
        counter,
        strongGust(.hush, "birds", "The birds hush"),
        strongGust(.trigger, "woodpecker", "The woodpecker calls"),
    ])
    func shares(_ purpose: Purpose) -> (hush: Double, trigger: Double) {
        var lines: [String] = []
        for seed in UInt64(1)...4 {
            var conductor = conductor(seed: seed, scene: scene, purpose: purpose)
            lines += conductor.run(to: 3600).reports.map(\.line)
        }
        let gusts = Double(lines.filter { $0 == "Strong gust" }.count)
        #expect(gusts > 300)
        return (
            Double(lines.filter { $0 == "The birds hush" }.count) / gusts,
            Double(lines.filter { $0 == "The woodpecker calls" }.count) / gusts
        )
    }
    let relax = shares(.relax)
    let focus = shares(.focus)
    #expect((0.4...0.6).contains(relax.hush) && (0.4...0.6).contains(focus.hush))
    #expect((0.4...0.6).contains(relax.trigger))
    #expect((0.15...0.35).contains(focus.trigger))
}

// MARK: - Sleep

@Test(arguments: [false, true])
func sleepSettlesOverTwentyMinutesOrTwoWithFastForward(fastForward: Bool) {
    var conductor = conductor(purpose: .sleep)
    conductor.fastForward = fastForward
    let seconds = fastForward ? 120.0 : 1200.0
    _ = conductor.run(to: seconds / 2)
    #expect(abs(conductor.settle - 0.5) < 0.01)
    _ = conductor.run(from: seconds / 2 + 0.1, to: seconds - 1)
    #expect(conductor.settle < 1)
    _ = conductor.run(from: seconds - 0.9, to: seconds + 0.1)
    #expect(conductor.settle == 1)
}

@Test func afterTwentyMinutesOfSleepTheSceneStaysAtItsSettledLevel() {
    for seed in UInt64(1)...3 {
        var conductor = conductor(seed: seed, scene: forestWithStream(woodpecker: true), purpose: .sleep)
        conductor.levelMovementDb = 0
        conductor.controls["wind"]?.set(.swell, to: 0)
        _ = conductor.run(to: 1300)
        let settled = Dictionary(
            uniqueKeysWithValues: conductor.scene.elements.map {
                ($0.id, conductor.level(of: $0.id))
            })
        let (_, levels) = conductor.record(from: 1300.1, to: 3600)
        for (element, byTick) in levels {
            #expect(byTick.values.allSatisfy { db($0 / settled[element]!) <= 0.01 }, "\(element)")
        }
        // The Sections no longer move the Dials, so the event rates stay down too.
        #expect(conductor.dialValues.values.allSatisfy { abs($0 - 0.5) < 1e-3 })
    }
}

@Test func whenSleepHasSettledTheBirdsCallAtAboutFivePercentAndTheStreamIsThreeDecibelsQuieter() {
    var scene = forestWithStream()
    // One Section with every Dial in the middle, so the Purpose's Section size changes nothing.
    scene.sections = [Section(id: "calm", label: "Calm", dialTargets: ["wind": 0.5, "activity": 0.5], next: ["calm"])]
    var relaxCalls: [EventPlay] = []
    var settledCalls: [EventPlay] = []
    for seed in UInt64(1)...20 {
        var relax = conductor(seed: seed, scene: scene)
        relaxCalls += relax.run(to: 3600).plays.filter { $0.element == "birds" }

        var sleep = conductor(seed: seed, scene: scene, purpose: .sleep)
        sleep.levelMovementDb = 0
        _ = sleep.advance(to: 0)
        let startStream = sleep.level(of: "stream")
        let startBirds = sleep.level(of: "birds")
        _ = sleep.run(from: 0.1, to: 1200)
        settledCalls += sleep.run(from: 1200.1, to: 7200).plays.filter { $0.element == "birds" }
        // The first tick has already settled 1/12000 of the way.
        #expect(abs(db(sleep.level(of: "stream") / startStream) + 3) < 1e-3)
        #expect(abs(db(sleep.level(of: "birds") / startBirds) + 8) < 1e-3)
    }
    let share = (Double(settledCalls.count) / 6000) / (Double(relaxCalls.count) / 3600)
    #expect((0.035...0.065).contains(share))
    func meanDistance(_ plays: [EventPlay]) -> Double { plays.map(\.distance).reduce(0, +) / Double(plays.count) }
    #expect(meanDistance(settledCalls) > meanDistance(relaxCalls) + 0.2)
}

@Test func asSleepSettlesTheGustsGetWeaker() {
    func windRangeDb(_ levels: [Double]) -> Double { db(levels.max()! / levels.min()!) }
    var relax = conductor()
    relax.levelMovementDb = 0
    let relaxRange = windRangeDb(relax.levelsPerTick(of: "wind", to: 600))
    var sleep = conductor(purpose: .sleep)
    sleep.levelMovementDb = 0
    let settled = sleep.levelsPerTick(of: "wind", to: 1800).suffix(6000)
    // At Gusts 0.5 the lull is 6 dB below full; settled, the setting falls to 0.1 and the lull to 1.2 dB.
    #expect(relaxRange > 4)
    #expect(windRangeDb(Array(settled)) < 1.3)
}

@Test func asSleepSettlesReactionsGetRarer() {
    let hush = Reaction(cue: .event, source: "birds", effect: .hush, target: "woodpecker", note: "A bird calls")
    let scene = testSceneWithWoodpecker([hush])
    var relax = conductor(scene: scene)
    let relaxCommands = relax.run(to: 1200)
    #expect(relaxCommands.reports.count == relaxCommands.plays.filter { $0.element == "birds" }.count)

    var calls = 0
    var lines = 0
    for seed in UInt64(1)...10 {
        var sleep = conductor(seed: seed, scene: scene, purpose: .sleep)
        _ = sleep.run(to: 1200)
        let commands = sleep.run(from: 1200.1, to: 4800)
        calls += commands.plays.filter { $0.element == "birds" }.count
        lines += commands.reports.count
    }
    #expect(calls > 100)
    // Settled, a Reaction keeps 30% of its chance.
    #expect((0.2...0.4).contains(Double(lines) / Double(calls)))
}

@Test func afterTwentyMinutesOfSleepTheSharpWoodpeckerNoLongerPlays() {
    var early: [EventPlay] = []
    var late: [EventPlay] = []
    for seed in UInt64(1)...10 {
        var conductor = conductor(seed: seed, scene: forestWithStream(woodpecker: true), purpose: .sleep)
        early += conductor.run(to: 300).plays
        _ = conductor.run(from: 300.1, to: 1199.9)
        late += conductor.run(from: 1200, to: 3600).plays
    }
    #expect(early.contains { $0.element == "woodpecker" })
    #expect(!late.contains { $0.element == "woodpecker" })
    #expect(late.contains { $0.element == "birds" })
}

@Test func whenTheUserPicksRelaxAfterSleepTheSettleGoesAwayOverSeveralSeconds() {
    var birdsBack = 0
    var woodpeckerBack = 0
    for seed in UInt64(1)...40 {
        var conductor = conductor(seed: seed, scene: forestWithStream(woodpecker: true), purpose: .sleep)
        conductor.levelMovementDb = 0
        _ = conductor.run(to: 1300)
        conductor.purpose = .relax
        conductor.levelMovementDb = 0
        var settle: [Double] = []
        var stream: [Double] = []
        var plays: [EventPlay] = []
        for tick in 13001...14800 {
            plays += conductor.advance(to: Double(tick) / 10).plays
            settle.append(conductor.settle)
            stream.append(conductor.level(of: "stream"))
        }
        // Index 9 is 1 s after the change and index 49 is 5 s after it.
        #expect(settle[9] > 0.7)
        #expect(settle[48] > 0 && settle[49] == 0)
        #expect(zip(stream, stream.dropFirst()).allSatisfy { abs(db($1 / $0)) < 0.25 })
        #expect(db(stream[49] / stream[0]) > 2.5)
        // The events come back at their Relax rate, the sharp woodpecker too.
        if plays.contains(where: { $0.element == "birds" && $0.time < 1360 }) { birdsBack += 1 }
        if plays.contains(where: { $0.element == "woodpecker" }) { woodpeckerBack += 1 }
    }
    // At the Relax rates, birds call within 60 s in about 85% of runs and the woodpecker within 180 s in about
    // 75% (measured over 40 seeds). Without the recovery neither comes back.
    #expect(birdsBack >= 30)
    #expect(woodpeckerBack >= 24)
}

// MARK: - Rate 0

@Test func anElementAtRateZeroPlaysAgainWhenItsRateRises() {
    var scene = testScene()
    scene.dials = [Dial(id: "busy", label: "Busy", user: Control(label: "Busy", initial: 0))]
    scene.sections = [Section(id: "calm", label: "Calm", dialTargets: ["busy": 0.5], next: ["calm"])]
    scene.elements[1].responses = ["busy": DialResponse(rate: DialPair(atZero: 0, atOne: 1))]
    for seed in UInt64(1)...10 {
        var conductor = conductor(seed: seed, scene: scene)
        #expect(conductor.run(to: 60).plays.isEmpty)
        conductor.userDials["busy"] = 1
        // The Dial eases up over about 12 s. Before the fix, the Element never played again.
        #expect(!conductor.run(from: 60.1, to: 180).plays.isEmpty)
    }
}
