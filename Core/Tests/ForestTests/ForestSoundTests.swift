import Foundation
import TestSupport
import Testing

@testable import Conductor
@testable import Renderer

@Test(.needsRecordings) func atFirstPlayTheWindIsClearlyLouderThanTheStream() throws {
    let scene = try forest()
    for seed in UInt64(1)...3 {
        var conductor = forestConductor(seed: seed, scene: scene)
        var mix = Mix()
        var windOverStreamDb: [Double] = []
        for tick in 0...6000 {
            mix.apply(conductor.advance(to: Double(tick) / 10))
            windOverStreamDb.append(mix.bedDb("wind", in: scene) - mix.bedDb("stream", in: scene))
        }

        // In sound, with each bed's measured level: about 7.5 dB louder, and louder on every tick, gust lulls included.
        #expect(windOverStreamDb.reduce(0, +) / Double(windOverStreamDb.count) > 7)
        #expect(windOverStreamDb.min()! > 1)
    }
}

@Test(.needsRecordings) func atTheMiddleGustsSettingGustsComeAboutEveryFifteenToTwentyFiveSeconds() throws {
    let scene = try forest()
    #expect(scene.element("wind").controls.swell?.initial == 0.5)
    var strengths: [Double] = []
    for seed in UInt64(1)...3 {
        var conductor = forestConductor(seed: seed, scene: scene)
        let gusts = conductor.run(to: 7200).gusts
        let gaps = zip(gusts, gusts.dropFirst()).map { $1.start - $0.start }

        // The mean time from one gust's start to the next, as the Sections move the Wind Dial.
        #expect((15...25).contains(gaps.reduce(0, +) / Double(gaps.count)))
        #expect(gusts.allSatisfy { $0.rise <= 2.5 && $0.fall <= 4 })
        strengths += gusts.map(\.strength)
    }
    #expect(strengths.min()! < 0.35 && strengths.max()! > 0.75)
}

@Test(.needsRecordings) func withGustsFullyLeftTheWindPlaysWithNoGusts() throws {
    var conductor = forestConductor(scene: try forest())
    conductor.controls["wind"]?.set(.swell, to: 0)
    let (commands, gusts) = conductor.run(to: 1800)
    let cutoffs = commands.compactMap { if case .setTone("wind", let cutoff) = $0 { cutoff } else { nil } }

    #expect(gusts.isEmpty)
    // The tone stays at the lull's, which with no gusts is fully bright.
    #expect(cutoffs == [20000])
    #expect(!commands.reports.contains { $0.line.contains("gust") })
}

/// Three hours of the Forest in one Section, without its first ten minutes.
private struct Stretch {
    static let seconds = 10200.0

    /// When the stretch starts, in seconds.
    var start: Double
    var events: [EventPlay] = []
    var gusts: [Gust] = []
    /// The wind's level on each tick from `start`.
    var windLevels: [Double] = []

    func perHour(_ count: Int) -> Double { Double(count) * 3600 / Self.seconds }

    func plays(of element: String) -> [EventPlay] { events.filter { $0.element == element } }

    /// The ticks of the gust, as indices of `windLevels`.
    private func ticks(of gust: Gust) -> ClosedRange<Int> {
        Int(((gust.start - start) * 10).rounded(.up))...Int(((gust.end - start) * 10).rounded(.down))
    }

    /// The wind's highest level in each gust, in dB.
    var gustPeaksDb: [Double] {
        gusts.map { 20 * log10(windLevels[ticks(of: $0)].max()!) }
    }

    /// The wind's mean level in dB.
    var windDb: Double { mean(windLevels.map { 20 * log10($0) }) }

    /// How far each gust lifts the wind above its level when the gust starts, in dB.
    var gustSwingsDb: [Double] {
        zip(gusts, gustPeaksDb).map { gust, peak in peak - 20 * log10(windLevels[ticks(of: gust).lowerBound]) }
    }
}

private func mean(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }

/// The Forest held in `from` for three hours, then in `to` for three hours. Also returns each Dial's value on each
/// second after the change.
private func enter(_ to: String, from: String) throws -> (before: Stretch, after: Stretch, dials: [[String: Double]]) {
    var conductor = forestConductor(scene: try forest().held(in: from, then: to))
    let change = 108_000
    var stretches = [Stretch(start: 600), Stretch(start: Double(change) / 10 + 600)]
    var dials: [[String: Double]] = []
    var mix = Mix()
    for tick in 0..<(2 * change) {
        if tick == change { conductor.startNextSection() }
        let time = Double(tick) / 10
        let (commands, gusts) = conductor.run(from: time, to: time)
        mix.apply(commands)
        if tick >= change, tick % 10 == 0 { dials.append(conductor.dialValues) }
        let stretch = tick < change ? 0 : 1
        let start = stretches[stretch].start
        guard time >= start else { continue }
        stretches[stretch].events += commands.plays
        // A gust needs its whole span in the stretch.
        stretches[stretch].gusts += gusts.filter { $0.start >= start && $0.end < start + Stretch.seconds - 10 }
        stretches[stretch].windLevels.append(mix.levels["wind"]!)
    }
    #expect(conductor.section.id == to)
    return (stretches[0], stretches[1], dials)
}

/// Over several seconds: 1 s after the change each Dial has moved less than a tenth of the way, and 60 s after it more
/// than nine tenths.
private func expectSeveralSeconds(_ dials: [[String: Double]], from: [String: Double], to: [String: Double]) {
    for (dial, target) in to {
        let start = from[dial]!
        #expect(abs(dials[1][dial]! - start) < 0.1 * abs(target - start))
        #expect(abs(dials[60][dial]! - target) < 0.1 * abs(target - start))
    }
}

@Test(.needsRecordings) func whenTheForestEntersBreezyTheGustsGetStrongerAndMoreFrequentAndTheBirdsCallLess() throws {
    let (calm, breezy, dials) = try enter("breezy", from: "calm")

    // With Relax the Dials move half of a Section's full move from the middle.
    expectSeveralSeconds(dials, from: ["wind": 0.4, "activity": 0.5], to: ["wind": 0.675, "activity": 0.4])
    #expect(breezy.perHour(breezy.gusts.count) > 1.1 * calm.perHour(calm.gusts.count))
    #expect(mean(breezy.gustSwingsDb) > mean(calm.gustSwingsDb) + 1)
    #expect(mean(breezy.gustPeaksDb) > mean(calm.gustPeaksDb) + 0.5)
    #expect(breezy.plays(of: "birds").count < calm.plays(of: "birds").count * 8 / 10)
}

/// The Dial targets of the Sections that lead to lively, at the Relax size.
private let dialTargets = [
    "calm": ["wind": 0.4, "activity": 0.5], "breezy": ["wind": 0.675, "activity": 0.4],
    "lively": ["wind": 0.375, "activity": 0.7],
]

@Test(.needsRecordings, arguments: ["calm", "breezy"])
func whenTheForestEntersLivelyTheBirdsCallMoreAndNearerTheWoodpeckerMoreAndTheWindGetsSofter(from: String) throws {
    let (before, lively, dials) = try enter("lively", from: from)
    let birds = (before: before.plays(of: "birds"), after: lively.plays(of: "birds"))

    expectSeveralSeconds(dials, from: dialTargets[from]!, to: dialTargets["lively"]!)
    #expect(birds.after.count > birds.before.count * 11 / 10)
    #expect(mean(birds.after.map(\.distance)) < mean(birds.before.map(\.distance)) - 0.03)
    #expect(lively.plays(of: "woodpecker").count > before.plays(of: "woodpecker").count * 11 / 10)
    #expect(lively.windDb < before.windDb - 0.3)
}
