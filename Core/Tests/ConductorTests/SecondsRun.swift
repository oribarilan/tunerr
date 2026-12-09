@testable import Conductor

/// Drives the composer of a Scene whose Sections last seconds, as the conductor does: a compose call every tick with a
/// window up to 1 s ahead and never past the end of the next bar, and a Tempo Dial that the clock takes on the next
/// bar line the composed notes have not reached. Each Section starts at its time on a window boundary, so that the
/// notes do not depend on the tick size. The Kalimba and Drift composer tests share it.
struct SecondsRun<C: Composer> {
    var composer: C
    var generator: SeededGenerator
    var clock: MusicClock
    var purpose: Purpose
    var settle = 0.0
    /// How fast the settle rises, per second of the run, up to 1.
    var settlePerSecond = 0.0
    var amounts: [String: Double] = [:]
    /// The Purpose's factor on the length of a Section without bars, as `ComposerContext.sectionScale`.
    var sectionScale = 1.0
    /// The Sections and the times they start, in time order. The first starts at 0.
    var schedule: [(time: Double, section: Section)]
    /// Each window, what the composer wrote in it, and the composer right after.
    var outputs: [(window: Range<Double>, output: ComposerOutput, composer: C)] = []
    /// The bar line on which the clock took the requested tempo.
    var tempoLine: Double?
    var time = 0.0
    private(set) var composedUntil = 0.0
    private var tempo: Double
    private var requestedTempo: Double

    init(_ composer: C, clock: MusicClock, schedule: [(Double, Section)], purpose: Purpose = .relax, seed: UInt64) {
        self.composer = composer
        self.clock = clock
        self.schedule = schedule.map { (time: $0.0, section: $0.1) }
        self.purpose = purpose
        generator = SeededGenerator(seed: seed)
        tempo = clock.bpm
        requestedTempo = clock.bpm
    }

    var notes: [Note] { outputs.flatMap(\.output.notes) }
    var releases: [HeldRelease] { outputs.flatMap(\.output.releases) }

    func notes(on layer: String) -> [Note] { notes.filter { $0.layer == layer } }

    mutating func run(until seconds: Double, tick: Double = 0.25) {
        while time < seconds { self.tick(tick) }
    }

    mutating func setTempo(_ bpm: Double) { requestedTempo = bpm }

    /// A Remix as the conductor makes it: the composer remixes, and the Section starts with the next window.
    mutating func remix(to section: Section) {
        composer.remix(using: &generator)
        schedule.append((time, section))
    }

    /// One tick: composes the next window, then moves the time on by `seconds`.
    mutating func tick(_ seconds: Double) {
        clock.advance(to: time)
        let nextLine = clock.time(ofStep: (clock.bar + 1) * clock.stepsPerBar)
        if requestedTempo != tempo, composedUntil <= nextLine {
            clock.setTempo(requestedTempo)
            tempo = requestedTempo
            tempoLine = nextLine
        }
        let lastLine = clock.time(ofStep: (clock.bar + 2) * clock.stepsPerBar)
        let start = max(composedUntil, time)
        var end = min(time + min(clock.barSeconds, 1), lastLine)
        if let change = schedule.first(where: { $0.time > start })?.time { end = min(end, change) }
        if start < end {
            let section = schedule.last { $0.time <= start }!.section
            let context = ComposerContext(
                clock: clock, window: start..<end, section: section, sectionEndBar: .max, nextSection: section,
                purpose: purpose, settle: min(settle + settlePerSecond * time, 1), amounts: amounts,
                sectionScale: sectionScale)
            let output = composer.compose(context, using: &generator)
            outputs.append((start..<end, output, composer))
            composedUntil = end
        }
        time += seconds
    }
}
