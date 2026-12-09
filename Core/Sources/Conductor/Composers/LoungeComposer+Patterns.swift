import Foundation

/// The five Lounge layers. Each is the id of a composed Element in the Scene file.
enum LoungeLayer: String, CaseIterable, Sendable {
    case brushes, rim, guitar, bass, vibes

    /// The prototype's default busy, used when the Element has no Amount (lounge.html:199-203).
    var defaultAmount: Double {
        switch self {
        case .brushes: 0.4
        case .rim: 0.3
        case .guitar: 0.5
        case .bass: 0.35
        case .vibes: 0.45
        }
    }

    /// The layer's level in dB at energy 0 and at energy 1 (lounge.html:199-203, `edb`; applied at lounge.html:576).
    var energyDb: (low: Double, high: Double) {
        switch self {
        case .brushes: (-5, 1)
        case .rim: (-3, 0)
        case .guitar: (0, 0)
        case .bass, .vibes: (-1, 1)
        }
    }

    /// The brushes and the rim (lounge.html:206).
    var isDrum: Bool { self == .brushes || self == .rim }
}

/// One step of a layer's pattern (lounge.html:236-269, 309).
struct LoungeHit: Equatable, Sendable {
    enum Thumb { case root, fifth }
    enum Degree { case root, fifth, third, approach }

    var velocity: Double
    var kick = 0.0
    var tap = 0.0
    /// The guitar's chord stroke.
    var stroke = 0.0
    var thumb: Thumb?
    /// The guitar plays the next chord an eighth early.
    var anticipates = false
    var degree: Degree?
    var midi = 0
    /// In steps.
    var length = 0
}

/// The fill on a Section's last cycle in Relax (lounge.html:571-573).
enum LoungeFill: Sendable { case roll, stop, count }

/// What a Section does: its energy, the parts that play and its progressions (lounge.html:209-216).
struct LoungeSectionRule: Sendable {
    enum Progressions: Sendable { case intro, home, bridge, solo, calm }

    var energy: Double
    var parts: Set<LoungeLayer>
    var progressions: Progressions
    /// The vibes take a solo.
    var solo = false

    /// The rule of the Section with this id; an unknown id gets the verse's.
    init(id: String) {
        let all = Set(LoungeLayer.allCases)
        switch id {
        case "intro": (energy, parts, progressions) = (0.25, [.rim, .guitar, .bass], .intro)
        case "bridge": (energy, parts, progressions) = (0.6, all, .bridge)
        case "solo": (energy, parts, progressions, solo) = (0.78, all, .solo, true)
        case "calm": (energy, parts, progressions) = (0.2, [.guitar, .bass, .vibes], .calm)
        case "hush": (energy, parts, progressions) = (0.06, [.guitar, .vibes], .calm)
        default: (energy, parts, progressions) = (0.5, all, .home)
        }
    }
}

extension LoungeComposer {
    /// How long a ringing note sounds after its note-off: one release time constant of the prototype. Guitar 0.06 s
    /// (lounge.html:436), bass 0.06 s (lounge.html:453), vibes 0.15 s after the pedal lifts 0.3 s past the note
    /// (lounge.html:467).
    static let guitarTail = 0.06
    static let bassTail = 0.06
    static let vibesTail = 0.3 + 0.15
    /// The renderer's release fade (`Voice.releaseSeconds`): the fade starts this much before the tail ends.
    static let releaseFade = 0.03

    /// The notes of one step at its swung time (lounge.html:473-503). Each note gets the layer's level for the
    /// energy.
    mutating func notes(
        atStep step: Int, time: Double, stepSeconds: Double, using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        var notes: [Note] = []
        let chord = half[step >= 8 ? 1 : 0]
        let next = step == 15 ? ahead ?? chord : step == 7 ? half[1] : chord
        let energy = energy
        let note = {
            (layer: LoungeLayer, voice: String, midi: Int?, velocity: Double, time: Double, release: Double?) in
            let (low, high) = layer.energyDb
            let gain = pow(10, (low + (high - low) * energy) / 20)
            return Note(
                layer: layer.rawValue, voice: voice, midi: midi, velocity: velocity * gain, time: time,
                release: release)
        }
        // A brush sweep on every beat, on the step itself (lounge.html:478).
        if active.contains(.brushes), step % 2 == 0, !(fill == .stop && step >= 8) {
            let voice = Self.sweep(stepSeconds: stepSeconds) + (generator.uniform() < 0.5 ? "a" : "b")
            notes.append(note(.brushes, voice, nil, 0.6 + 0.6 * energy, time, nil))
        }
        for layer in LoungeLayer.allCases {
            // The count-in plays although the brushes rest until the next Section: the prototype means it to
            // ("Brushes count the band in", lounge.html:572), but its skip of resting layers (485) silences it.
            let countIn = fill == .count && layer == .brushes && step >= 12
            guard let hit = hit(layer, atStep: step), active.contains(layer) || countIn else { continue }
            let velocity = hit.velocity * (0.88 + generator.uniform() * 0.24)  // lounge.html:486
            let at = time + (generator.uniform() - 0.5) * 0.008
            switch layer {
            case .brushes:  // lounge.html:487: the tap 4 ms after the kick.
                if hit.kick > 0 { notes.append(note(layer, "kick", nil, hit.kick * velocity / hit.velocity, at, nil)) }
                if hit.tap > 0 {
                    notes.append(note(layer, "tap", nil, hit.tap * velocity / hit.velocity, at + 0.004, nil))
                }
            case .rim:  // lounge.html:488
                notes.append(note(layer, "rim", nil, velocity, at, nil))
            case .guitar:  // lounge.html:489-491, 439-444
                let until = min(nextHit(.guitar, after: step) { $0.stroke > 0 }, step + (energy < 0.3 ? 6 : 2))
                let held = Double(until - step) * stepSeconds * 0.9
                let played = hit.anticipates ? next : chord
                let low = 40 + MusicTheory.pitchClass(played.chord.root - 40)  // the thumb on E2 to Eb3
                if let thumb = hit.thumb {
                    let midi = thumb == .root ? low : low + 7 > 52 ? low - 5 : low + 7
                    let end = at + max(held, 0.5)
                    notes.append(
                        note(layer, "guitar", midi, 0.5 * velocity, at, end + Self.guitarTail - Self.releaseFade))
                }
                guard hit.stroke > 0 else { continue }
                let gap = 0.004 + generator.uniform() * 0.006  // the fingers pluck nearly together
                for (index, midi) in played.notes.enumerated() {
                    let start = at + Double(index) * gap
                    let level = hit.stroke * velocity / hit.velocity * (0.85 + 0.3 * generator.uniform())
                    let release = start + held + Self.guitarTail - Self.releaseFade
                    notes.append(note(layer, "guitar", midi, level, start, release))
                }
            case .bass:  // lounge.html:492-498
                let root = Self.bassNote(chord.chord.root)
                let fifth = root + (chord.chord.quality == .halfDiminished ? 6 : 7)
                let midi =
                    switch hit.degree ?? .root {
                    case .root: root
                    case .fifth: fifth - (fifth > 47 ? 12 : 0)
                    case .third: root + (chord.chord.quality.tones.first { [3, 4, 0].contains($0) } ?? 0)
                    case .approach: Self.bassNote(next.chord.root) + [-1, 1].randomElement(using: &generator)!
                    }
                let held = Double(min(5, nextHit(.bass, after: step) { _ in true } - step)) * stepSeconds * 0.92
                notes.append(note(layer, "bass", midi, velocity, at, at + held + Self.bassTail - Self.releaseFade))
            case .vibes:  // lounge.html:499
                let held = Double(hit.length) * stepSeconds
                notes.append(
                    note(layer, "vibes", hit.midi, velocity, at, at + held + Self.vibesTail - Self.releaseFade))
            }
        }
        return notes
    }

    /// The bass note of a root, from C2 to B2 (lounge.html:336).
    static func bassNote(_ root: Int) -> Int { 36 + MusicTheory.pitchClass(root - 36) }

    /// The sweep recorded at the tempo nearest the bar's, 110, 124 or 140 BPM; a step is an eighth (lounge.html:231).
    static func sweep(stepSeconds: Double) -> String {
        let bpm = 60 / stepSeconds / 2
        let take = [110, 124, 140].min { abs(Double($0) - bpm) < abs(Double($1) - bpm) }!
        return "sweep-\(take)"
    }

    /// The step's hit, or the fill's on a Section's last cycle (lounge.html:480-484).
    func hit(_ layer: LoungeLayer, atStep step: Int) -> LoungeHit? {
        switch (fill, layer) {
        case (.roll, .brushes) where step >= 12:
            let rise = 0.35 + 0.15 * Double(step - 12)
            return LoungeHit(velocity: rise, kick: step == 12 ? 0.5 : 0, tap: rise)
        case (.roll, .rim) where step >= 14: return LoungeHit(velocity: 0.6)
        case (.stop, .brushes) where step >= 8: return step == 8 ? LoungeHit(velocity: 0.5, kick: 0.5) : nil
        case (.stop, .rim) where step >= 8: return nil
        case (.count, .brushes) where step >= 12: return step % 2 == 0 ? LoungeHit(velocity: 0.45, tap: 0.45) : nil
        default: return patterns[layer]?[step] ?? nil
        }
    }

    /// The next step of the layer's pattern with a hit that passes the test, or 16 (lounge.html:276).
    func nextHit(_ layer: LoungeLayer, after step: Int, where test: (LoungeHit) -> Bool) -> Int {
        let pattern = patterns[layer] ?? []
        return (step + 1..<16).first { pattern.indices.contains($0) && pattern[$0].map(test) == true } ?? 16
    }

    /// A new pattern for the layer. The vibes get theirs from their phrases (lounge.html:270).
    mutating func generate(_ layer: LoungeLayer, using generator: inout some RandomNumberGenerator) {
        guard layer != .vibes else { return }
        patterns[layer] = (0..<16).map { newHit(layer, atStep: $0, using: &generator) }
    }

    /// Makes one to three steps new, and the first step (lounge.html:271-275).
    mutating func mutate(_ layer: LoungeLayer, using generator: inout some RandomNumberGenerator) {
        guard layer != .vibes, patterns[layer] != nil else { return }
        for _ in 0..<1 + Int(generator.uniform() * 3) {
            let step = Int(generator.uniform() * 16)
            let new = newHit(layer, atStep: step, using: &generator)
            patterns[layer]?[step] = new
        }
        let first = newHit(layer, atStep: 0, using: &generator)
        patterns[layer]?[0] = first
    }

    /// One step of a new pattern. The layer's Amount, pushed by the energy, sets the chances (lounge.html:234-269).
    private func newHit(_ layer: LoungeLayer, atStep step: Int, using generator: inout some RandomNumberGenerator)
        -> LoungeHit?
    {
        let busy = busy(layer)
        switch layer {
        case .brushes:
            var kick = 0.0
            var tap = 0.0
            if step % 8 == 0 {
                kick = 0.6
            } else if step % 8 == 3 {
                kick = generator.uniform() < 0.3 + busy * 0.5 ? 0.4 : 0
            }
            if step % 4 == 2 {
                tap = 0.7
            } else if step % 2 == 1, generator.uniform() < busy * 0.35 {
                tap = 0.25
            }
            return kick > 0 || tap > 0 ? LoungeHit(velocity: max(kick, tap), kick: kick, tap: tap) : nil
        case .rim:  // The bossa clave.
            if [0, 3, 6, 10, 13].contains(step) { return LoungeHit(velocity: step == 0 ? 0.85 : 0.7) }
            return generator.uniform() < busy * 0.12 ? LoungeHit(velocity: 0.35) : nil
        case .guitar:
            let thumb: LoungeHit.Thumb? = step % 4 == 0 ? (step % 8 == 0 ? .root : .fifth) : nil
            var stroke = 0.0
            if [0, 2, 5, 7, 9, 12, 14].contains(step) {
                stroke = step == 0 || generator.uniform() < 0.65 + 0.35 * busy ? (step % 4 == 0 ? 0.75 : 0.6) : 0
            } else if [3, 11, 15].contains(step), generator.uniform() < busy * 0.3 {
                stroke = 0.45
            }
            let anticipates = (step == 7 || step == 15) && generator.uniform() < 0.6
            guard stroke > 0 || thumb != nil else { return nil }
            return LoungeHit(velocity: max(stroke, 0.45), stroke: stroke, thumb: thumb, anticipates: anticipates)
        case .bass:
            switch step % 8 {
            case 0: return LoungeHit(velocity: 0.9, degree: .root)
            case 3: return LoungeHit(velocity: 0.7, degree: .fifth)
            case 4: return generator.uniform() < busy * 0.7 ? LoungeHit(velocity: 0.6, degree: .fifth) : nil
            case 6: return generator.uniform() < busy * 0.4 ? LoungeHit(velocity: 0.5, degree: .third) : nil
            case 7: return generator.uniform() < busy * 0.6 ? LoungeHit(velocity: 0.55, degree: .approach) : nil
            default: return nil
            }
        case .vibes:
            return nil
        }
    }

    /// The vibes pattern of a cycle: a phrase of one or two cycles from chord tones on the strong eighths and scale
    /// tones between, ending on a long note, then a rest of some cycles (lounge.html:292-314).
    mutating func vibesCycle(using generator: inout some RandomNumberGenerator) {
        patterns[.vibes] = Array(repeating: nil, count: 16)
        guard active.contains(.vibes) else { return }
        var starting = false
        if phraseLeft <= 0 {
            if restLeft > 0 {
                restLeft -= 1
                return
            }
            phraseLeft = rule.solo ? 2 : 1 + (generator.uniform() < 0.3 ? 1 : 0)
            starting = true
        }
        let busy = busy(.vibes)
        let last = phraseLeft == 1
        let density = rule.solo ? 0.9 : 0.35 + 0.45 * busy
        let lengths = rule.solo ? [1, 1, 1, 2, 2, 3] : [1, 2, 2, 3, 3, 4]
        var step = starting ? Int(generator.uniform() * 4) : 0
        while step < 16 {
            if step > 0, generator.uniform() > density {
                step += [1, 2].randomElement(using: &generator)!
                continue
            }
            let strong = step % 2 == 0
            let midi = nearNote(tonePool(half[step >= 8 ? 1 : 0].chord, strong: strong), using: &generator)
            var length = lengths.randomElement(using: &generator)!
            if last, step + length >= 12 { length = 16 - step }
            patterns[.vibes]?[step] = LoungeHit(
                velocity: strong ? 0.75 : 0.55, midi: midi, length: min(length, 16 - step))
            vibesLast = midi
            step += length
        }
        phraseLeft -= 1
        if phraseLeft <= 0 {
            restLeft =
                rule.solo
                ? (generator.uniform() < 0.6 ? 0 : 1)
                : Int(((1 - busy) * 2 + generator.uniform() + 2 * mood.settle).rounded())
        }
    }

    /// The vibes notes in 65...86: the chord's tones and root on a strong eighth, and also the key's major scale
    /// between, without the note a semitone above the root (lounge.html:279-284).
    private func tonePool(_ chord: Chord, strong: Bool) -> [Int] {
        var classes = Set(([0] + chord.quality.tones).map { MusicTheory.pitchClass(chord.root + $0) })
        if !strong {
            let scale = [0, 2, 4, 5, 7, 9, 11].map { MusicTheory.pitchClass(key! + $0) }
            classes.formUnion(scale.filter { MusicTheory.pitchClass($0 - chord.root) != 1 })
        }
        return (65...86).filter { classes.contains(MusicTheory.pitchClass($0)) }
    }

    /// A note of the pool near the last one, pulled back toward the middle of the range (lounge.html:285-291).
    private func nearNote(_ pool: [Int], using generator: inout some RandomNumberGenerator) -> Int {
        let pull = vibesLast > 80 ? -1 : vibesLast < 69 ? 1 : 0
        let weights = pool.map { midi -> Double in
            let distance = midi - vibesLast
            if distance == 0 { return 0.15 }
            if abs(distance) > 7 { return 0.02 }
            return 1 / Double(abs(distance)) * (distance.signum() == pull ? 2 : 1)
        }
        var remaining = generator.uniform() * weights.reduce(0, +)
        for (midi, weight) in zip(pool, weights) {
            remaining -= weight
            if remaining <= 0 { return midi }
        }
        return pool.last!
    }
}
