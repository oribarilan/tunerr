@testable import Conductor

/// Drives a composer as the conductor does: windows up to 1 s ahead of each tick and never past the end of the next
/// bar, and Sections that follow a plan (the last one repeats). The track B composer tests share it.
struct ComposerRun<C: Composer> {
    var composer: C
    var generator: SeededGenerator
    var clock: MusicClock
    var purpose = Purpose.relax
    var settle = 0.0
    /// How fast the settle rises, per second of the run, up to 1.
    var settlePerSecond = 0.0
    var amounts: [String: Double] = [:]
    var outputs: [(window: Range<Double>, output: ComposerOutput)] = []
    /// The composer's energy after each window.
    var energies: [Double] = []
    var time = 0.0
    private let energy: KeyPath<C, Double>
    private let plan: [Section]
    private var planIndex = 0
    private var sectionEndBar: Int
    private var composedUntil = 0.0

    init(_ composer: C, clock: MusicClock, plan: [Section], energy: KeyPath<C, Double>, seed: UInt64) {
        self.composer = composer
        self.clock = clock
        self.plan = plan
        self.energy = energy
        sectionEndBar = plan[0].bars!
        generator = SeededGenerator(seed: seed)
    }

    var notes: [Note] { outputs.flatMap(\.output.notes) }

    /// Ticks until the clock reaches the bar.
    mutating func run(bars: Int, tick: Double = 0.25) {
        while clock.bar < bars { self.tick(tick) }
    }

    /// One tick: composes the next window, then moves the time on by `seconds`.
    mutating func tick(_ seconds: Double = 0.25) {
        clock.advance(to: time)
        while clock.bar >= sectionEndBar {
            planIndex += 1
            sectionEndBar += section(planIndex).bars!
        }
        let lastLine = clock.time(ofStep: (clock.bar + 2) * clock.stepsPerBar)
        let start = max(composedUntil, time)
        let end = min(time + min(clock.barSeconds, 1), lastLine)
        if start < end {
            let context = ComposerContext(
                clock: clock, window: start..<end, section: section(planIndex), sectionEndBar: sectionEndBar,
                nextSection: section(planIndex + 1), purpose: purpose,
                settle: min(settle + settlePerSecond * time, 1), amounts: amounts)
            outputs.append((start..<end, composer.compose(context, using: &generator)))
            energies.append(composer[keyPath: energy])
            composedUntil = end
        }
        time += seconds
    }

    private func section(_ index: Int) -> Section { plan[min(index, plan.count - 1)] }
}
