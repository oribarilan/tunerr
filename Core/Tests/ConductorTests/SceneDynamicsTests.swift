import Foundation
import Testing

@testable import Conductor

/// A Scene whose one Dial, Wind, has the targets 0.2 in "low" and 0.8 in "high". At the Relax size of 0.5,
/// the Dial goes between 0.35 and 0.65.
private func lowHighScene() -> Scene {
    var scene = testScene()
    scene.start = "low"
    scene.sections = [
        Section(id: "low", label: "Low", dialTargets: ["wind": 0.2], next: ["high"]),
        Section(id: "high", label: "High", dialTargets: ["wind": 0.8], next: ["low"]),
    ]
    return scene
}

/// The wind Dial on each 100 ms tick from `from` up to `to`.
private func windDial(_ conductor: inout SceneConductor<SeededGenerator>, from: Double, to: Double) -> [Double] {
    (Int((from * 10).rounded())...Int((to * 10).rounded())).map { tick in
        _ = conductor.advance(to: Double(tick) / 10)
        return conductor.dialValues["wind"]!
    }
}

@Test func dialMovesTowardANewTargetOverSeveralSeconds() {
    var conductor = conductor(scene: lowHighScene())
    #expect(windDial(&conductor, from: 0, to: 10).allSatisfy { abs($0 - 0.35) < 1e-9 })

    conductor.startNextSection()
    let values = windDial(&conductor, from: 10.1, to: 60)
    #expect(conductor.section.id == "high")
    #expect(zip(values, values.dropFirst()).allSatisfy { $0 < $1 && $1 - $0 < 0.01 })
    // Index 10 is 1 s after the change and index 50 is 5 s after it.
    #expect(values[10] < 0.4)
    #expect(values[50] < 0.5)
    #expect(values.last! > 0.64 && values.last! < 0.65)
}

@Test func fastForwardShortensSectionsAndSpeedsUpDialChanges() throws {
    var conductor = conductor(scene: lowHighScene())
    _ = conductor.run(to: 30)
    conductor.fastForward = true
    var reports: [(line: String, time: Double)] = []
    var dialByTick: [Int: Double] = [:]
    for tick in 301...6000 {
        reports += conductor.advance(to: Double(tick) / 10).reports
        dialByTick[tick] = conductor.dialValues["wind"]
    }
    // Turning fast-forward on ends the Section within 10 s.
    #expect(try #require(reports.first).time <= 40.1)
    let lengths = zip(reports, reports.dropFirst()).map { $1.time - $0.time }
    #expect(lengths.count > 25)
    #expect(lengths.allSatisfy { (10 - 1e-9...20.1 + 1e-9).contains($0) })

    // With a 3 s ease, 9.9 s after each change the Dial is within 0.03 of the new target.
    for report in reports.dropLast() {
        let target = report.line == "Test: high" ? 0.65 : 0.35
        let dial = try #require(dialByTick[Int((report.time * 10).rounded()) + 99])
        #expect(abs(dial - target) < 0.03)
    }
}

@Test func sectionLastsSixtyToOneHundredFiftySeconds() {
    var lengths: [Double] = []
    for seed in UInt64(1)...5 {
        var conductor = conductor(seed: seed, scene: lowHighScene())
        // The first Section is held 3 minutes, so count from the first change.
        let times = conductor.run(to: 3600).reports.map(\.time)
        lengths += zip(times, times.dropFirst()).map { $1 - $0 }
    }
    #expect(lengths.count > 100)
    // A Section ends on the first tick at or after its end, so up to one 100 ms tick late.
    #expect(lengths.allSatisfy { (60...150.1 + 1e-9).contains($0) })
    #expect(lengths.min()! < 70 && lengths.max()! > 140)
}

@Test func whenLivelyEndsTheNextSectionIsOneThatLivelyListsAndThePurposeAllows() {
    // With Relax the start Section lasts 3 minutes. Sleep does not allow lively, so a switch to Sleep ends it.
    func nextAfterLively(_ purpose: Purpose) -> Set<String> {
        Set(
            (UInt64(1)...40).map { seed in
                var conductor = conductor(seed: seed, scene: forestLikeScene(start: "lively"))
                conductor.purpose = purpose
                _ = conductor.run(to: purpose == .relax ? 180 : 0)
                return conductor.section.id
            })
    }
    #expect(nextAfterLively(.relax) == ["calm", "breezy", "hush"])
    #expect(nextAfterLively(.sleep) == ["calm", "hush"])
}

@Test func startNextSectionChangesTheSectionOnTheNextTickAndReportsIt() {
    var conductor = conductor(scene: forestLikeScene(start: "lively"))
    _ = conductor.run(to: 5)
    conductor.startNextSection()
    let reports = conductor.advance(to: 5.1).reports
    let lines = ["calm": "The forest turns calm", "breezy": "The forest turns breezy", "hush": "The forest hushes"]
    #expect(conductor.section.id != "lively")
    #expect(reports.map(\.line) == [lines[conductor.section.id]])
    #expect(reports.map(\.time) == [5.1])
}

@Test func sectionWithoutANoteIsReportedByTheSceneTitleAndItsLabel() {
    var conductor = conductor(scene: lowHighScene())
    conductor.startNextSection()
    #expect(conductor.advance(to: 0).reports.map(\.line) == ["Test: high"])
}

@Test func sectionsMoveAUserDialAroundTheUsersValue() {
    var scene = testScene()
    scene.dials[0].user = Control(label: "Wind", initial: 0.8)
    var conductor = conductor(scene: scene)
    // The calm Section's 0.3 is 0.2 below the middle. At the Relax size of 0.5, the Dial sits 0.1 below the
    // user's value.
    #expect(abs(conductor.dialValues["wind"]! - 0.7) < 1e-9)

    conductor.userDials["wind"] = 0.3
    _ = conductor.run(to: 100)
    #expect(abs(conductor.dialValues["wind"]! - 0.2) < 0.01)
}

@Test func whenActivityRisesTheBirdsCallMoreOftenAndNearer() {
    var scene = forestLikeScene(start: "hush", sectionLength: 300...300)
    scene.setNext(of: "hush", to: ["lively"])
    scene.setNext(of: "lively", to: ["lively"])
    var low: [EventPlay] = []
    var high: [EventPlay] = []
    // Runs bunch the calls, so one seed gives too few for a steady count.
    for seed in UInt64(1)...10 {
        var conductor = conductor(seed: seed, scene: scene)
        low += conductor.run(to: 240).plays
        // Hush ends at 300 s. Leave a minute for the Activity Dial to rise.
        _ = conductor.run(from: 240.1, to: 360)
        high += conductor.run(from: 360.1, to: 600).plays
    }

    func meanDistance(_ plays: [EventPlay]) -> Double { plays.map(\.distance).reduce(0, +) / Double(plays.count) }
    // At the Relax size, Activity goes from 0.275 to 0.7: the Dials give about twice the rate and 0.13 nearer.
    #expect(!low.isEmpty)
    #expect(high.count > low.count * 3 / 2)
    #expect(meanDistance(high) < meanDistance(low) - 0.1)
}

@Test func anElementAddedToTheSceneFollowsTheSectionsUnchanged() throws {
    var scene = forestLikeScene(start: "hush", sectionLength: 120...120)
    scene.setNext(of: "hush", to: ["lively"])
    let sectionsBefore = scene.sections.map { "\($0.id) \($0.dialTargets) \($0.next)" }
    var frogs = scene.elements[1]
    frogs.id = "frogs"
    frogs.responses = ["activity": DialResponse(levelDb: DialPair(atZero: -6, atOne: 6))]
    scene.elements.append(frogs)
    #expect(scene.sections.map { "\($0.id) \($0.dialTargets) \($0.next)" } == sectionsBefore)

    var conductor = conductor(scene: scene)
    conductor.levelMovementDb = 0
    let levels = conductor.levelsPerTick(of: "frogs", to: 240)
    // At the Relax size, hush puts Activity at 0.275 (-2.7 dB) and lively at 0.7 (2.4 dB).
    let user = 0.6 * 0.6
    #expect(abs(levels[1199] - user * SceneConductor<SeededGenerator>.gain(db: -2.7)) < 1e-6)
    #expect(try #require(levels.last) > user * SceneConductor<SeededGenerator>.gain(db: 2.2))
}

@Test func quietBirdsGetLouderInALivelySectionButStayNearTheUsersSetting() {
    var scene = forestLikeScene()
    scene.setNext(of: "calm", to: ["lively"])
    scene.setNext(of: "lively", to: ["lively"])
    var conductor = conductor(scene: scene)
    conductor.levelMovementDb = 0
    conductor.controls["birds"]?.set(.volume, to: 0.2)
    let user = 0.2 * 0.2
    let calm = conductor.levelsPerTick(of: "birds", to: 30)
    conductor.startNextSection()
    var lively: [Double] = []
    for tick in 301...1200 {
        lively.append(conductor.advance(to: Double(tick) / 10).levels(of: "birds").last ?? lively.last ?? calm.last!)
    }

    #expect(calm.allSatisfy { $0 < user })
    #expect(lively.last! > user)
    let offsetsDb = (calm + lively).map { 20 * log10($0 / user) }
    #expect(offsetsDb.allSatisfy { abs($0) <= 2 })
}

@Test func runSpacingGrowsAsASpeedDialFalls() {
    var scene = testScene()
    scene.start = "fast"
    scene.sectionLength = 600...600
    scene.dials = [Dial(id: "speed", label: "Speed")]
    scene.sections = [
        Section(id: "fast", label: "Fast", dialTargets: ["speed": 1], next: ["slow"]),
        Section(id: "slow", label: "Slow", dialTargets: ["speed": 0], next: ["slow"]),
    ]
    scene.elements[1].responses = ["speed": DialResponse(runGap: DialPair(atZero: 3, atOne: 1))]

    func meanGapInRuns(_ plays: [EventPlay]) -> Double {
        let gaps = runsBySide(plays).flatMap { run in zip(run, run.dropFirst()).map { $1.time - $0.end } }
        return gaps.reduce(0, +) / Double(gaps.count)
    }
    var conductor = conductor(scene: scene)
    let fast = conductor.run(to: 600).plays
    // At the Relax size, the Dial falls from 0.75 to 0.25 at 600 s. Leave a minute for it to settle.
    _ = conductor.run(from: 600.1, to: 660)
    let slow = conductor.run(from: 660.1, to: 1260).plays
    // The factor goes from 1.5 to 2.5, so the gaps get about 1.7 times longer.
    #expect(meanGapInRuns(slow) > meanGapInRuns(fast) * 1.3)
}

@Test(arguments: 1...50 as ClosedRange<UInt64>)
func turningFastForwardOnReachesADifferentSectionWithinTenSeconds(seed: UInt64) {
    var conductor = conductor(seed: seed, scene: forestLikeScene())
    _ = conductor.run(to: 30)
    conductor.fastForward = true
    let reports = conductor.run(from: 30.1, to: 40.1).reports
    #expect(conductor.section.id != "calm")
    #expect(reports.map(\.line).contains(conductor.section.note!))
}

@Test func fastForwardInFocusReachesOnlyAnAllowedSection() {
    for seed in 1...20 as ClosedRange<UInt64> {
        var conductor = conductor(seed: seed, scene: forestLikeScene(), purpose: .focus)
        conductor.fastForward = true
        _ = conductor.run(to: 10.1)
        #expect(conductor.section.id == "breezy")
    }
}
