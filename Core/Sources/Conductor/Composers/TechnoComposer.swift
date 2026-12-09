import Foundation

/// Composes Techno as `prototypes/techno/tunerr-techno.html` does: 16-step patterns for kick, hats, clap, perc, bass,
/// chords and acid that mutate every 4 bars, a chord loop that moves every 8 bars, a clap fill at the end of a
/// Section, a crash when the energy rises, and a clap roll with a riser into the drop. Each rule cites the line of that
/// file that it follows. The master high-pass sweep of the build and the level wander of each layer (line 390) are left
/// out: the engine's level movement moves each layer. The crash and the riser play on their own layer, `build`.
public struct TechnoComposer: Composer {
    var patterns: [TechnoLayer: [TechnoHit?]] = [:]
    var active: Set<TechnoLayer> = []
    /// From 0 to 1. It eases toward the Section's energy, pushes each layer's Amount up or down and brightens the
    /// voices (167, 169).
    private(set) var energy = 0.3
    /// An index into `progression`.
    private(set) var chordIndex = 0
    /// The next bar to compose.
    private(set) var nextBar = 0
    private var amounts: [String: Double] = [:]
    private var purpose = Purpose.relax
    private var amountsUsed: [TechnoLayer: Double] = [:]
    private var sectionID: String?
    private var sectionStartBar = 0
    private var sectionEnergy = 0.55
    private var rule = TechnoSectionRule(id: "groove")
    private var pending: [Note] = []

    public init() {}

    /// What a bar adds to the patterns: nothing, the clap fill of a Section's last bar, or bar 0 or 1 of the build.
    enum BarRole: Equatable {
        case plain, fill
        case build(Int)
    }

    public mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        purpose = context.purpose
        amounts = context.amounts
        let clock = context.clock
        let window = context.window
        // Each bar is composed when the window first reaches its line; its notes wait until their window comes.
        nextBar = max(nextBar, clock.step(atOrAfter: window.lowerBound) / clock.stepsPerBar)
        while nextBar <= clock.bar + 1, clock.time(ofStep: nextBar * clock.stepsPerBar) < window.upperBound {
            composeBar(nextBar, context, using: &generator)
            nextBar += 1
        }
        // After a clock jump, the notes before the window are in the past.
        pending.removeAll { $0.time < window.lowerBound }
        let notes = pending.filter { $0.time < window.upperBound }.sorted { $0.time < $1.time }
        pending.removeAll { $0.time < window.upperBound }
        return ComposerOutput(notes: notes, busTone: nil)
    }

    /// The conductor picks at random from the Section's `next` list, as the prototype does (376).
    public func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        nil
    }

    /// New patterns for every layer on the same chord.
    public mutating func remix(using generator: inout some RandomNumberGenerator) {
        for layer in TechnoLayer.allCases { generate(layer, using: &generator) }
    }

    /// Starts a Section or moves on one bar in it, then writes the notes of the bar's steps from the window's start.
    /// Bars at and after `sectionEndBar` belong to the next Section.
    private mutating func composeBar(
        _ bar: Int, _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) {
        let clock = context.clock
        let line = clock.time(ofStep: bar * clock.stepsPerBar)
        let inNext = bar >= context.sectionEndBar
        let section = inNext ? context.nextSection : context.section
        let end = inNext ? section.bars.map { context.sectionEndBar + $0 } ?? .max : context.sectionEndBar
        if sectionID == nil || (inNext ? sectionStartBar != context.sectionEndBar : sectionID != section.id) {
            sectionStartBar = inNext ? context.sectionEndBar : bar
            startSection(section, at: max(line, context.window.lowerBound), using: &generator)
        } else {
            advanceBar(bar - sectionStartBar, using: &generator)
        }
        let role = role(ofBar: bar, end: end)
        switch role {
        case .build(let index):  // 381
            active.insert(.clap)
            if index == 0 { addRiser(from: bar, to: end, clock: clock, notBefore: context.window.lowerBound) }
        case .fill:  // 382
            active.insert(.clap)
        case .plain:
            break
        }
        regenerateWhereTheAmountMoved(using: &generator)
        let first = bar * clock.stepsPerBar
        let stepSeconds = (clock.time(ofStep: first + clock.stepsPerBar) - line) / Double(clock.stepsPerBar)
        for step in 0..<clock.stepsPerBar {
            let time = clock.time(ofStep: first + step)
            guard time >= context.window.lowerBound else { continue }
            let notes = notes(
                atStep: step % 16, bar: bar, role: role, time: time, stepSeconds: stepSeconds, using: &generator)
            // A note may start a few ms before its step; it never starts before its bar's line, so that the conductor
            // can still change the tempo or end the Section there, nor before the window after a clock jump.
            pending += notes.map { note in
                var note = note
                note.time = max(note.time, line, context.window.lowerBound)
                return note
            }
        }
    }

    /// A Section starts: its energy, the parts that play, new patterns, a crash at `time` when the energy rises and the
    /// next chord (357-372). Focus starts no crash. After a clock jump, `time` is the window's start, not the line.
    private mutating func startSection(
        _ section: Section, at time: Double, using generator: inout some RandomNumberGenerator
    ) {
        let first = sectionID == nil
        rule = TechnoSectionRule(id: section.id)
        sectionID = section.id
        sectionEnergy = section.energy ?? rule.energy
        let rising = sectionEnergy > energy + 0.15  // 358
        energy += (sectionEnergy - energy) * 0.6  // 361
        for layer in TechnoLayer.allCases {
            var on = rule.parts.contains(layer)
            if on, layer != .kick, generator.uniform() < 0.15 { on = false }  // 364: a part sits out now and then.
            if !on, rule.acidJoins, layer == .acid, generator.uniform() < 0.4 { on = true }  // 365
            if on { active.insert(layer) } else { active.remove(layer) }
            generate(layer, using: &generator)
        }
        if rising, !first, purpose != .focus {  // 369
            pending.append(Note(layer: "build", voice: "crash", midi: nil, velocity: 1, time: time, release: nil))
        }
        chordIndex = (chordIndex + 1) % Self.progression.count  // 370
    }

    /// One more bar of the Section: the energy eases, the patterns mutate every 4 bars and the chord moves every 8
    /// (378-380).
    private mutating func advanceBar(_ sectionBar: Int, using generator: inout some RandomNumberGenerator) {
        energy += (sectionEnergy - energy) * 0.5
        if sectionBar % 4 == 0 {
            for layer in TechnoLayer.allCases { mutate(layer, using: &generator) }
        }
        if sectionBar % 8 == 0 { chordIndex = (chordIndex + 1) % Self.progression.count }
    }

    /// The last 2 bars of a build Section build into the drop (336), unless the Purpose is Focus; the last bar of any
    /// other Section has a clap fill (337).
    private func role(ofBar bar: Int, end: Int) -> BarRole {
        if rule.build {
            return bar >= end - 2 && purpose != .focus ? .build(bar - (end - 2)) : .plain
        }
        return bar == end - 1 ? .fill : .plain
    }

    /// A riser from the build's first bar line to the drop's (381): the shortest file at least as long, released on
    /// the drop's line. The drop's line comes from the tempo the clock has now. After a clock jump into the build, the
    /// riser starts at the window's start (`notBefore`) and still ends on the drop.
    private mutating func addRiser(from bar: Int, to end: Int, clock: MusicClock, notBefore: Double) {
        let start = clock.time(ofStep: bar * clock.stepsPerBar)
        let drop = clock.time(ofStep: end * clock.stepsPerBar)
        let tempo = Self.riserTempos.first { Self.riserSeconds($0) >= drop - start - 1e-6 } ?? Self.riserTempos.last!
        pending.append(
            Note(
                layer: "build", voice: "riser-\(tempo)", midi: nil, velocity: 1, time: max(start, notBefore),
                release: drop))
    }

    /// A new Amount makes a new pattern for the layer from the next bar line.
    private mutating func regenerateWhereTheAmountMoved(using generator: inout some RandomNumberGenerator) {
        for layer in TechnoLayer.allCases where amountsUsed[layer] != amount(layer) {
            generate(layer, using: &generator)
        }
    }

    /// The layer's Amount, or the prototype's busy when the Element has none (148-154).
    func amount(_ layer: TechnoLayer) -> Double { amounts[layer.rawValue] ?? layer.defaultAmount }

    /// The layer's Amount pushed up or down by the energy (169).
    func busy(_ layer: TechnoLayer) -> Double {
        min(max(amount(layer) + (energy - 0.55) * 0.7, 0), 1)
    }

    /// A new pattern for the layer. The chords always play something (203-206).
    mutating func generate(_ layer: TechnoLayer, using generator: inout some RandomNumberGenerator) {
        patterns[layer] = (0..<16).map { hit(layer, atStep: $0, using: &generator) }
        amountsUsed[layer] = amount(layer)
        keepAStab(layer, using: &generator)
    }

    /// Makes one to three steps new (207-210).
    mutating func mutate(_ layer: TechnoLayer, using generator: inout some RandomNumberGenerator) {
        guard patterns[layer] != nil else { return }
        for _ in 0..<1 + Int(generator.uniform() * 3) {
            let step = Int(generator.uniform() * 16)
            let new = hit(layer, atStep: step, using: &generator)
            patterns[layer]?[step] = new
        }
        keepAStab(layer, using: &generator)
    }

    /// At least one stab per bar (205, 209).
    private mutating func keepAStab(_ layer: TechnoLayer, using generator: inout some RandomNumberGenerator) {
        if layer == .stab, patterns[.stab]?.allSatisfy({ $0 == nil }) == true {
            patterns[.stab]?[[3, 6, 10, 14].randomElement(using: &generator)!] = TechnoHit(velocity: 0.8)
        }
    }

    /// The chord loop; bass and acid follow the root (141-146). The stab files are rendered per chord.
    static let progression: [(name: String, root: Int)] = [("am7", 33), ("am7", 33), ("fmaj7", 29), ("dm7", 38)]

    var chord: (name: String, root: Int) { Self.progression[chordIndex] }

    /// The tempos of the riser files, shortest file first. A file lasts 32 steps at its tempo.
    static let riserTempos = [142, 126, 112]
    static func riserSeconds(_ tempo: Int) -> Double { 32 * 60 / (4 * Double(tempo)) }
}
