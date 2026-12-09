import Foundation

/// The six Lofi layers. Each is the id of a composed Element in the Scene file.
enum LofiLayer: String, CaseIterable, Sendable {
    case drums, hats, keys, bass, melody, vinyl

    /// The prototype's default busy, used when the Element has no Amount (lofi.html:197-202).
    var defaultAmount: Double {
        switch self {
        case .drums: 0.4
        case .hats, .keys, .vinyl: 0.45
        case .bass, .melody: 0.35
        }
    }

    /// The layer's level in dB at energy 0 and at energy 1 (lofi.html:197-202, `edb`; applied at lofi.html:552).
    var energyDb: (low: Double, high: Double) {
        switch self {
        case .drums: (-3, 1)
        case .hats: (-6, 1)
        case .keys: (1, -1)
        case .bass: (-2, 1)
        case .melody: (0, 0)
        case .vinyl: (0, -2)
        }
    }
}

/// One step of a layer's pattern (lofi.html:232-262).
struct LofiHit: Equatable, Sendable {
    var velocity: Double
    var kick = 0.0
    var snare = 0.0
    var open = false
    var bassOffset = 0
    /// A bass note a step from the next chord's root.
    var approach = false
    var midi = 0
    /// In steps.
    var length = 0
}

/// What a Section does: its energy, the parts that play and what happens to the chords (lofi.html:207-214).
struct LofiSectionRule {
    enum Chords { case home, new, keep }

    var energy: Double
    var parts: Set<LofiLayer>
    /// The chance that the melody plays in a Section that sets one.
    var melodyChance: Double?
    var chords: Chords

    /// The rule of the Section with this id; an unknown id gets the groove's.
    init(id: String) {
        let all = Set(LofiLayer.allCases)
        switch id {
        case "intro": (energy, parts, melodyChance, chords) = (0.2, [.keys, .vinyl], nil, .home)
        case "variation": (energy, parts, melodyChance, chords) = (0.6, all, nil, .new)
        case "breakdown": (energy, parts, melodyChance, chords) = (0.25, [.keys, .bass, .melody, .vinyl], nil, .keep)
        case "back": (energy, parts, melodyChance, chords) = (0.65, all, nil, .home)
        case "drift": (energy, parts, melodyChance, chords) = (0.1, [.keys, .vinyl], nil, .keep)
        default: (energy, parts, melodyChance, chords) = (0.5, all.subtracting([.melody]), 0.4, .home)
        }
    }
}

extension LofiComposer {
    /// How long a ringing note sounds after its note-off: one of the prototype's release time constants. The files
    /// hold their sustain longer, so a longer tail would ring into the next chord at full level. Keys 0.15 s
    /// (lofi.html:389), bass 0.06 s (lofi.html:402), melody 0.2 s (lofi.html:410).
    static let keysTail = 0.15
    static let bassTail = 0.06
    static let melodyTail = 0.2
    /// The renderer's release fade (`Voice.releaseSeconds`): the fade starts this much before the tail ends.
    static let releaseFade = 0.03

    /// The notes of one step at its swung time (lofi.html:446-469). Each note gets the layer's level for the energy.
    mutating func notes(
        atStep step: Int, time: Double, stepSeconds: Double, using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        var notes: [Note] = []
        for layer in LofiLayer.allCases {
            var hit = patterns[layer]?[step] ?? nil
            if layer == .drums, fillBar, step >= 12 {  // lofi.html:452
                let rise = 0.3 + 0.17 * Double(step - 12)
                hit = LofiHit(velocity: rise, kick: step == 12 ? 0.6 : 0, snare: rise)
            }
            guard let hit, active.contains(layer) else { continue }
            let velocity = hit.velocity * (0.88 + generator.uniform() * 0.24)  // lofi.html:454
            let (low, high) = layer.energyDb
            let gain = pow(10, (low + (high - low) * energy) / 20)
            let note = { (voice: String, midi: Int?, velocity: Double, time: Double, release: Double?) in
                Note(
                    layer: layer.rawValue, voice: voice, midi: midi, velocity: velocity * gain, time: time,
                    release: release)
            }
            let held = Double(nextHit(layer, after: step) - step) * stepSeconds
            switch layer {
            case .drums:  // lofi.html:456-457: the snare is laid back.
                if hit.kick > 0 {
                    let at = time + (generator.uniform() - 0.5) * 0.003
                    notes.append(note("kick", nil, hit.kick * velocity / hit.velocity, at, nil))
                }
                if hit.snare > 0 {
                    // The ghost notes are 0.22 (lofi.html:241) and have their own recording.
                    let voice = hit.snare < 0.61 ? "snare-ghost" : "snare"
                    let at = time + 0.008 + generator.uniform() * 0.008
                    notes.append(note(voice, nil, hit.snare * velocity / hit.velocity, at, nil))
                }
            case .hats:  // lofi.html:458
                let at = time + (generator.uniform() - 0.5) * 0.01
                notes.append(note(hit.open ? "hat-open" : "hat", nil, velocity, at, nil))
            case .keys:  // lofi.html:459, 393-396: the chord as a loose roll, mostly upward.
                let start = time + generator.uniform() * 0.006
                let up = generator.uniform() < 0.7
                let gap = 0.006 + generator.uniform() * 0.012
                let chord = up ? voicing ?? [] : (voicing ?? []).reversed()
                for (index, midi) in chord.enumerated() {
                    let at = start + Double(index) * gap
                    let release = at + held + 0.05 + Self.keysTail - Self.releaseFade
                    notes.append(note("keys", midi, velocity * (0.85 + 0.3 * generator.uniform()), at, release))
                }
            case .bass:  // lofi.html:460-463
                let next = progression[(chordIndex + 1) % progression.count]
                let midi =
                    hit.approach
                    ? MusicTheory.lowest(next.root, from: 33) + [-1, 1, -2].randomElement(using: &generator)!
                    : MusicTheory.lowest(chord.root, from: 33) + hit.bassOffset
                let at = time + (generator.uniform() - 0.5) * 0.006
                let length = min(6 * stepSeconds, held) * 0.9
                notes.append(note("bass", midi, velocity, at, at + length + Self.bassTail - Self.releaseFade))
            case .melody:  // lofi.html:464
                let at = time + (generator.uniform() - 0.5) * 0.01
                let length = Double(hit.length) * stepSeconds * 0.9
                notes.append(note("melody", hit.midi, velocity, at, at + length + Self.melodyTail - Self.releaseFade))
            case .vinyl:  // lofi.html:465: a pop anywhere in the step.
                notes.append(note("pop", nil, velocity, time + generator.uniform() * stepSeconds, nil))
            }
        }
        return notes
    }

    /// The next step of the layer's pattern with a hit, or 16 (lofi.html:272).
    func nextHit(_ layer: LofiLayer, after step: Int) -> Int {
        let pattern = patterns[layer] ?? []
        return (step + 1..<16).first { pattern.indices.contains($0) && pattern[$0] != nil } ?? 16
    }

    /// A new pattern for the layer. The keys always play something (lofi.html:263-266).
    mutating func generate(_ layer: LofiLayer, using generator: inout some RandomNumberGenerator) {
        patterns[layer] = (0..<16).map { hit(layer, atStep: $0, using: &generator) }
        keepTheKeysPlaying(layer)
    }

    /// Makes one to three steps new; the melody keeps its motif (lofi.html:267-271).
    mutating func mutate(_ layer: LofiLayer, using generator: inout some RandomNumberGenerator) {
        guard layer != .melody, patterns[layer] != nil else { return }
        for _ in 0..<1 + Int(generator.uniform() * 3) {
            let step = Int(generator.uniform() * 16)
            let new = hit(layer, atStep: step, using: &generator)
            patterns[layer]?[step] = new
        }
        keepTheKeysPlaying(layer)
    }

    private mutating func keepTheKeysPlaying(_ layer: LofiLayer) {
        if layer == .keys, patterns[.keys]?.allSatisfy({ $0 == nil }) == true {
            patterns[.keys]?[0] = LofiHit(velocity: 0.8)
        }
    }

    /// One step of a new pattern. The layer's Amount, pushed by the energy, sets the chances (lofi.html:232-262).
    private func hit(_ layer: LofiLayer, atStep step: Int, using generator: inout some RandomNumberGenerator)
        -> LofiHit?
    {
        let busy = busy(layer)
        switch layer {
        case .drums:
            var kick = 0.0
            var snare = 0.0
            if step == 0 {
                kick = 1
            } else if step == 10 {
                kick = generator.uniform() < 0.8 ? 0.85 : 0
            } else if [3, 7, 11, 15].contains(step), generator.uniform() < busy * 0.3 {
                kick = 0.5
            }
            if step == 4 || step == 12 {
                snare = 1
            } else if [2, 7, 9, 14, 15].contains(step), generator.uniform() < busy * 0.25 {
                snare = 0.22
            }
            return kick > 0 || snare > 0 ? LofiHit(velocity: max(kick, snare), kick: kick, snare: snare) : nil
        case .hats:
            if step % 2 == 0 {
                guard generator.uniform() < 0.85 + busy * 0.15 else { return nil }
                return LofiHit(
                    velocity: step % 4 == 2 ? 0.75 : 0.5, open: step == 14 && generator.uniform() < busy * 0.35)
            }
            return generator.uniform() < busy * 0.45 ? LofiHit(velocity: 0.25 + 0.15 * generator.uniform()) : nil
        case .keys:
            if step == 0 { return generator.uniform() < 0.92 ? LofiHit(velocity: 0.8) : nil }
            let weight = ([3: 0.15, 6: 0.45, 7: 0.3, 10: 0.4, 11: 0.2, 14: 0.35] as [Int: Double])[step] ?? 0
            return generator.uniform() < weight * busy * 1.6 ? LofiHit(velocity: 0.45 + 0.3 * generator.uniform()) : nil
        case .bass:
            switch step {
            case 0: return LofiHit(velocity: 0.9)
            case 10:
                guard generator.uniform() < 0.75 else { return nil }
                return LofiHit(velocity: 0.75, bassOffset: [0, 0, 7, 12].randomElement(using: &generator)!)
            case 15: return generator.uniform() < busy * 0.6 ? LofiHit(velocity: 0.5, approach: true) : nil
            default:
                let weight = ([3: 0.25, 6: 0.3, 7: 0.35, 13: 0.3] as [Int: Double])[step] ?? 0
                guard generator.uniform() < weight * busy * 1.5 else { return nil }
                return LofiHit(velocity: 0.55, bassOffset: [0, 7, 12, 10, 5].randomElement(using: &generator)!)
            }
        case .vinyl:  // The crackle density (lofi.html:259).
            return generator.uniform() < 0.015 + 0.1 * busy ? LofiHit(velocity: 0.3 + 0.7 * generator.uniform()) : nil
        case .melody:
            return nil
        }
    }

    /// A motif: a few notes of the major pentatonic, from one to six steps (lofi.html:277-285).
    mutating func newMotif(using generator: inout some RandomNumberGenerator) {
        var slots = [[0, 2, 3].randomElement(using: &generator)!]
        for step in [4, 6, 7, 8, 10, 11, 12] where slots.count < 6 && generator.uniform() < 0.45 { slots.append(step) }
        if slots.count < 3 { slots += [6, 10] }
        slots.sort()
        var index = melodyScale.count / 2 + Int(generator.uniform() * 3) - 1
        motif = slots.map { step in
            index = min(
                max(index + [-2, -1, -1, 1, 1, 2, 0].randomElement(using: &generator)!, 0), melodyScale.count - 1)
            return (step, index)
        }
        motifPlays = 0
    }

    /// The melody of a bar: the motif on odd bars of the Section, by chance, with one note changed every second time
    /// it plays (lofi.html:286-299). It stops once Sleep has settled past 0.6.
    mutating func melodyBar(_ sectionBar: Int, using generator: inout some RandomNumberGenerator) {
        patterns[.melody] = Array(repeating: nil, count: 16)
        guard active.contains(.melody), sectionBar % 2 == 1, !sleepStopsTheMelody,
            generator.uniform() <= (0.25 + 0.6 * busy(.melody)) * (1 - 0.7 * mood.settle)
        else { return }
        if motifPlays > 0, motifPlays % 2 == 0 {
            let note = Int(generator.uniform() * Double(motif.count))
            let moved = motif[note].index + [-1, 1, 2, -2].randomElement(using: &generator)!
            motif[note].index = min(max(moved, 0), melodyScale.count - 1)
        }
        for (number, note) in motif.enumerated() {
            let end = number + 1 < motif.count ? motif[number + 1].step : min(16, note.step + 6)
            let velocity = number == 0 ? 0.85 : 0.55 + 0.3 * generator.uniform()
            patterns[.melody]?[note.step] = LofiHit(
                velocity: velocity, midi: melodyScale[note.index], length: end - note.step)
        }
        motifPlays += 1
    }
}

extension RandomNumberGenerator {
    /// A random number from 0 up to 1, as the prototype's `R()`.
    mutating func uniform() -> Double { Double.random(in: 0..<1, using: &self) }
}
