/// The seven Techno layers. Each is the id of a composed Element in the Scene file.
enum TechnoLayer: String, CaseIterable, Sendable {
    case kick, hats, clap, perc, bass, stab, acid

    /// The prototype's busy, used when the Element has no Amount (148-154).
    var defaultAmount: Double {
        switch self {
        case .kick: 0.2
        case .hats, .bass, .acid: 0.5
        case .clap: 0.3
        case .perc, .stab: 0.4
        }
    }
}

/// One step of a layer's pattern (179-201).
struct TechnoHit: Equatable, Sendable {
    var velocity: Double
    var open = false
    /// A tom rather than a rim.
    var tom = false
    /// A tom's pitch in semitones.
    var pitch = 0
    /// Semitones above the chord root, for bass and acid.
    var note = 0
    var slide = false
}

/// What a Section does: its energy, the parts that play and whether it builds into the drop (159-166).
struct TechnoSectionRule {
    var energy: Double
    var parts: Set<TechnoLayer>
    var build = false
    /// The acid joins with chance 0.4 (365).
    var acidJoins = false

    /// The rule of the Section with this id; an unknown id gets the groove's.
    init(id: String) {
        switch id {
        case "intro": (energy, parts) = (0.3, [.kick, .hats, .perc])
        case "stripped": (energy, parts) = (0.45, [.kick, .bass, .perc])
        case "lift": (energy, parts, acidJoins) = (0.72, [.kick, .hats, .clap, .bass, .stab, .perc], true)
        case "peak": (energy, parts) = (0.95, Set(TechnoLayer.allCases))
        case "breakdown": (energy, parts, build) = (0.2, [.stab, .hats, .acid], true)
        default: (energy, parts) = (0.55, [.kick, .hats, .clap, .bass, .perc])
        }
    }
}

extension TechnoComposer {
    /// One step of a new pattern. The layer's Amount, pushed by the energy, sets the chances (179-201).
    func hit(_ layer: TechnoLayer, atStep step: Int, using generator: inout some RandomNumberGenerator) -> TechnoHit? {
        let busy = busy(layer)
        switch layer {
        case .kick:  // 182-184
            if step % 4 == 0 { return TechnoHit(velocity: 1) }
            return [7, 11, 14].contains(step) && generator.uniform() < busy * 0.5 ? TechnoHit(velocity: 0.45) : nil
        case .hats:  // 185-187
            if step % 4 == 2 { return TechnoHit(velocity: 0.9, open: true) }
            return generator.uniform() < 0.85 * busy ? TechnoHit(velocity: step % 2 == 1 ? 0.4 : 0.6) : nil
        case .clap:  // 188-190
            if step == 4 || step == 12 { return TechnoHit(velocity: 1) }
            return generator.uniform() < busy * 0.22 ? TechnoHit(velocity: 0.35) : nil
        case .perc:  // 191-193: a rim one time in three, else a tom.
            guard step % 4 != 0, generator.uniform() < 0.08 + busy * 0.35 else { return nil }
            let velocity = 0.5 + 0.5 * generator.uniform()
            let tom = Int(generator.uniform() * 3) > 0
            return TechnoHit(velocity: velocity, tom: tom, pitch: [0, 3, 7].randomElement(using: &generator)!)
        case .bass:  // 194-196
            guard step % 4 != 0, step % 4 == 2 || generator.uniform() < busy * 0.8 else { return nil }
            let velocity = 0.6 + 0.4 * generator.uniform()
            return TechnoHit(velocity: velocity, note: [0, 0, 0, 0, 12, 7, 0, 10].randomElement(using: &generator)!)
        case .stab:  // 197-198: more often on the off-steps.
            let chance = 0.03 + busy * 0.22 * (step % 2 == 1 ? 1.4 : 0.6)
            return generator.uniform() < chance ? TechnoHit(velocity: 0.6 + 0.4 * generator.uniform()) : nil
        case .acid:  // 199-200
            guard generator.uniform() < 0.3 + busy * 0.55 else { return nil }
            let velocity = generator.uniform() < 0.3 ? 1.0 : 0.6
            let note = [0, 0, 12, 3, 7, 10, 12, 15].randomElement(using: &generator)!
            return TechnoHit(velocity: velocity, note: note, slide: generator.uniform() < 0.2)
        }
    }
}
