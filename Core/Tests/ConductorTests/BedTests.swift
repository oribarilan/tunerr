import Testing

@testable import Conductor

@Test func windWithVariantsAAndCOnCrossfadesToCWithinFourMinutes() throws {
    var conductor = conductor()
    conductor.controls["wind"]?.setVariant(1, on: false)
    let fades = conductor.run(to: 1800).crossfades
    let first = try #require(fades.first)
    #expect(first.time == 0 && first.duration == 1.5)

    let rotations = fades.dropFirst()
    #expect(rotations.count >= 7)
    #expect(rotations.allSatisfy { $0.duration == 20 && [0, 2].contains($0.variant) })
    for (previous, next) in zip(fades, rotations) {
        #expect(next.variant != previous.variant)
        #expect((120...240).contains(next.time - previous.time))
    }
}

@Test func bedWithOneVariantOnDoesNotRotate() {
    var conductor = conductor()
    conductor.controls["wind"]?.setVariant(0, on: false)
    conductor.controls["wind"]?.setVariant(1, on: false)
    let fades = conductor.run(to: 1800).crossfades
    #expect(fades.count == 1)
    #expect(fades.first?.variant == 2)
}

@Test func gustRisesHoldsAndFallsBackToTheLull() throws {
    var conductor = conductor()
    conductor.levelMovementDb = 0
    conductor.controls["wind"]?.set(.swell, to: 1)
    let lull = 0.55 * 0.55 * 1.6 * SceneConductor<SeededGenerator>.gain(db: -12)
    let levels = conductor.levelsPerTick(of: "wind", to: 600)
    let gusts = stretches(of: levels) { $0 > lull * (1 + 1e-9) }
    #expect(gusts.count > 20)

    for gust in gusts.dropLast() {
        let peak = try #require(gust.max())
        let top = try #require(gust.firstIndex(of: peak))
        let topEnd = try #require(gust.lastIndex(of: peak))
        let rise = gust[...top]
        let fall = gust[topEnd...]
        #expect(zip(rise, rise.dropFirst()).allSatisfy { $0 < $1 })
        #expect(zip(fall, fall.dropFirst()).allSatisfy { $0 > $1 })
        // Ticks are 100 ms: rise up to 2.5 s, hold 0.2 to 1 s, fall up to 4 s.
        #expect(rise.count <= 26)
        #expect((2...11).contains(topEnd - top + 1))
        #expect(fall.count <= 41)
    }
    #expect(Set(gusts.compactMap { $0.max() }).count == gusts.count)
}

@Test func gustSoundsBrighterAtItsPeakThanInTheLull() throws {
    var conductor = conductor()
    conductor.controls["wind"]?.set(.swell, to: 1)
    let commands = conductor.run(to: 120)
    let cutoffs = commands.cutoffs(of: "wind")
    let lull = 20000 * 0.12
    #expect(abs(cutoffs[0] - lull) < 1e-6)
    #expect(try #require(cutoffs.max()) > lull * 2)
    #expect(cutoffs.allSatisfy { $0 >= lull - 1e-6 && $0 <= 18000 })
}

/// A prepare or a crossfade of a bed, with the time of the tick it came on.
enum BedStep: Equatable {
    case prepare(time: Double, variant: Int, startPoint: Double)
    case crossfade(BedCrossfade)
}

extension SceneConductor<SeededGenerator> {
    /// Runs every tick from `from` up to `to` and returns the wind's prepares and crossfades in order.
    mutating func windSteps(from: Double = 0, to: Double) -> [BedStep] {
        (Int((from * 10).rounded())...Int((to * 10).rounded())).flatMap { tick in
            let time = Double(tick) / 10
            return advance(to: time).compactMap { command -> BedStep? in
                switch command {
                case .prepare("wind", let variant, let startPoint):
                    .prepare(time: time, variant: variant, startPoint: startPoint)
                case .crossfade(let fade) where fade.element == "wind": .crossfade(fade)
                default: nil
                }
            }
        }
    }
}

@Test func eachRotationIsPreparedAtLeastThirtySecondsAheadWithTheSameVariantAndStartPoint() throws {
    var conductor = conductor()
    let steps = conductor.windSteps(to: 1800)
    guard case .crossfade(let first) = try #require(steps.first) else {
        Issue.record("The bed must start with a crossfade")
        return
    }
    #expect(first.duration == 1.5)
    // After the first crossfade, prepares and crossfades take turns.
    let pairs = stride(from: 1, to: steps.count - 1, by: 2).map { (steps[$0], steps[$0 + 1]) }
    #expect(pairs.count >= 7)
    var previous = first
    for (prepare, crossfade) in pairs {
        guard case .prepare(let time, let variant, let startPoint) = prepare, case .crossfade(let fade) = crossfade
        else {
            Issue.record("Expected a prepare and then a crossfade, got \(prepare) and \(crossfade)")
            return
        }
        #expect(fade.variant == variant && fade.startPoint == startPoint && fade.duration == 20)
        #expect(fade.time - time >= 30)
        // The renderer loads the next variant only once the last fade is over.
        #expect(time >= previous.time + previous.duration)
        previous = fade
    }
}

@Test func whenThePreparedVariantIsTurnedOffTheConductorPreparesAnotherThirtySecondsAhead() throws {
    var reference = conductor()
    let steps = reference.windSteps(to: 600)
    guard case .prepare(_, let prepared, _) = steps[1], case .crossfade(let rotation) = steps[2] else {
        Issue.record("Expected a prepare and then a crossfade, got \(steps[1]) and \(steps[2])")
        return
    }

    // The same seed runs the same up to 5 s before the rotation; then the prepared variant goes off.
    var conductor = conductor()
    let turnOff = rotation.time - 5
    _ = conductor.windSteps(to: turnOff - 0.1)
    conductor.controls["wind"]?.setVariant(prepared, on: false)
    let after = conductor.windSteps(from: turnOff, to: 600)
    guard case .prepare(let time, let variant, let startPoint) = try #require(after.first),
        case .crossfade(let fade) = after[1]
    else {
        Issue.record("Expected a prepare and then a crossfade, got \(after.prefix(2))")
        return
    }
    #expect(time == turnOff && variant != prepared)
    #expect(fade.variant == variant && fade.startPoint == startPoint)
    #expect(fade.time - time >= 30)
    #expect(!after.contains { if case .crossfade(let fade) = $0 { fade.variant == prepared } else { false } })
}

@Test func whenThePlayingVariantIsTurnedOffTheBedFadesQuicklyToThePreparedOne() throws {
    var conductor = conductor()
    let steps = conductor.windSteps(to: 9.9)
    guard case .crossfade(let first) = steps[0], case .prepare(_, let prepared, let startPoint) = steps[1] else {
        Issue.record("Expected a crossfade and then a prepare, got \(steps.prefix(2))")
        return
    }
    conductor.controls["wind"]?.setVariant(first.variant, on: false)
    guard case .crossfade(let fade) = try #require(conductor.windSteps(from: 10, to: 10).first) else {
        Issue.record("Expected a crossfade at 10 s")
        return
    }
    #expect(fade.variant == prepared && fade.startPoint == startPoint && fade.duration == 1.5)
}

/// The maximal stretches of consecutive values that match.
func stretches(of values: [Double], where matches: (Double) -> Bool) -> [[Double]] {
    var result: [[Double]] = []
    var current: [Double] = []
    for value in values {
        if matches(value) {
            current.append(value)
        } else if !current.isEmpty {
            result.append(current)
            current = []
        }
    }
    return current.isEmpty ? result : result + [current]
}
