import Foundation

/// The six Jam players. Each is the id of a composed Element in the Scene file.
enum JamLayer: String, CaseIterable, Sendable {
    case drums, bass, clav, keys, guitar, horn

    /// The prototype's default busy, used when the Element has no Amount (jam.html:195-200).
    var defaultAmount: Double { self == .keys ? 0.4 : 0.5 }

    /// How far the player sits behind (+) or ahead of (-) the beat, in seconds (jam.html:195-200).
    var feel: Double {
        switch self {
        case .drums: 0
        case .bass: 0.006
        case .clav: -0.003
        case .keys, .horn: 0.012
        case .guitar: 0.004
        }
    }

    /// How loose each note is: the most it strays from the feel, in seconds (jam.html:195-200).
    var jitter: Double {
        switch self {
        case .drums: 0.003
        case .bass, .clav: 0.005
        case .keys: 0.008
        case .guitar: 0.011
        case .horn: 0.014
        }
    }

    /// The guitar and the horn play phrases, not patterns (jam.html:203).
    var isLead: Bool { self == .guitar || self == .horn }
}

/// One step of a rhythm pattern (jam.html:254-291). The drums use the kick, snare and hat; the bass its tone, length
/// and pitch; the clav how many notes it chops, and how.
struct JamHit: Equatable, Sendable {
    var velocity = 0.0
    var kick = 0.0
    var snare = 0.0
    var hat = 0.0
    var openHat = false
    /// An index into the bass tones of the chord's quality.
    var tone = 0
    /// In steps.
    var length = 1
    /// The bass note, set when the bar's bass line is planned.
    var midi = 0
    var dead = false
    var slide = false
    /// How many of the voicing's top notes the clav plays.
    var chop = 0
    var mute = false
    /// The clav plays its notes upward.
    var up = true
}

/// A drum fill from `start` to the end of the bar, which takes the place of the drum pattern (jam.html:351-360).
struct JamFill: Sendable {
    struct Hit: Sendable {
        var voice: String
        var velocity: Double
    }

    var start: Int
    var hits: [Int: Hit]
}

extension JamComposer {
    /// One release time constant after the note-off: bass 0.03 s (jam.html:464), keys 0.3 s (jam.html:481).
    static let bassTail = 0.03
    static let keysTail = 0.3
    /// The renderer's release fade (`Voice.releaseSeconds`): the fade starts this much before the tail ends.
    static let releaseFade = 0.03
    /// The bass low-pass cutoffs of the voices `bass-b0` to `bass-b3`, in Hz.
    static let bassCutoffs = [500.0, 800, 1100, 1400]

    /// The chance weights of each step (jam.html:250-253).
    static let kickWeights = [1, 0, 0.12, 0.3, 0, 0, 0.3, 0.42, 0.15, 0, 0.55, 0.3, 0, 0, 0.28, 0.18]
    static let ghostWeights = [0, 0.15, 0.25, 0.5, 0, 0.3, 0.2, 0.6, 0, 0.5, 0.3, 0.35, 0, 0.25, 0.35, 0.55]
    static let bassWeights = [0, 0.15, 0.35, 0.5, 0.25, 0.2, 0.55, 0.45, 0.3, 0.15, 0.5, 0.45, 0.2, 0.35, 0.5, 0.4]
    static let clavWeights = [
        0.25, 0.1, 0.65, 0.45, 0.15, 0.55, 0.35, 0.6, 0.2, 0.1, 0.65, 0.45, 0.15, 0.55, 0.35, 0.5,
    ]

    /// The layer's Amount pushed by the energy, by a building solo (drums) and by a breakdown (bass), and pulled down
    /// as Sleep settles (jam.html:234).
    func busy(_ layer: JamLayer) -> Double {
        let heatPush = layer == .drums ? heat * 0.4 : 0
        let breakdownPush = sectionID == "breakdown" && layer == .bass ? 0.2 : 0
        let busy = (amount(layer) + (energy - 0.5) * 0.7 + heatPush + breakdownPush) * (1 - 0.8 * mood.settle)
        return min(max(busy, 0), 1)
    }

    /// The comping leaves room for a soloist (jam.html:235).
    var thin: Double { sectionID == "solo" ? 0.45 : sectionID == "trade" ? 0.65 : 1 }

    /// A new pattern for a player of the rhythm section (jam.html:299-303).
    mutating func generate(_ layer: JamLayer, using generator: inout some RandomNumberGenerator) {
        guard !layer.isLead else { return }
        patterns[layer] = (0..<16).map { newHit(layer, atStep: $0, using: &generator) }
        tidy(layer, using: &generator)
    }

    /// Makes one to three steps new (jam.html:304-307).
    mutating func mutate(_ layer: JamLayer, using generator: inout some RandomNumberGenerator) {
        guard patterns[layer] != nil else { return }
        for _ in 0..<1 + Int(generator.uniform() * 3) {
            let step = Int(generator.uniform() * 16)
            let new = newHit(layer, atStep: step, using: &generator)
            patterns[layer]?[step] = new
        }
        tidy(layer, using: &generator)
    }

    /// The clav chops at least twice a bar, and a bass note rings until the next one (jam.html:292-298).
    private mutating func tidy(_ layer: JamLayer, using generator: inout some RandomNumberGenerator) {
        if layer == .clav, sectionID != "hits", (patterns[.clav] ?? []).compactMap({ $0 }).count < 2 {
            patterns[.clav]?[[2, 10].randomElement(using: &generator)!] = JamHit(velocity: 0.8, chop: 3)
        }
        if layer == .bass, var pattern = patterns[.bass] {
            Self.ringUntilTheNextNote(&pattern)
            patterns[.bass] = pattern
        }
    }

    private static func ringUntilTheNextNote(_ line: inout [JamHit?]) {
        var next = 16
        for step in line.indices.reversed() {
            guard let length = line[step]?.length else { continue }
            line[step]?.length = min(length, next - step)
            next = step
        }
    }

    func hit(_ layer: JamLayer, atStep step: Int) -> JamHit? { patterns[layer]?[step] ?? nil }

    /// One step of a new pattern. The layer's busy sets the chances (jam.html:264-291).
    private func newHit(_ layer: JamLayer, atStep step: Int, using generator: inout some RandomNumberGenerator)
        -> JamHit?
    {
        if sectionID == "hits" { return stab(layer, atStep: step, using: &generator) }
        let busy = busy(layer)
        switch layer {
        case .drums:
            let kick =
                step == 0
                ? 1
                : generator.uniform() < Self.kickWeights[step] * (0.25 + busy) ? 0.55 + 0.35 * generator.uniform() : 0
            var snare = step == 4 || step == 12 ? 1.0 : 0
            if snare == 0, kick == 0, generator.uniform() < Self.ghostWeights[step] * busy * 1.2 {
                snare = 0.1 + 0.14 * generator.uniform()  // a ghost note
            }
            var hat = 0.0
            if step % 4 == 0 {
                hat = 0.75
            } else if step % 2 == 0 {
                hat = generator.uniform() < 0.4 + busy ? 0.5 : 0
            } else {
                hat = generator.uniform() < busy * 0.65 ? 0.28 : 0
            }
            let open =
                (step == 14 && generator.uniform() < 0.2 + 0.3 * busy)
                || (step == 6 && generator.uniform() < 0.1 * busy)
            if open { hat = 0.6 }
            guard kick > 0 || snare > 0 || hat > 0 else { return nil }
            return JamHit(kick: kick, snare: snare, hat: hat, openHat: open)
        case .bass:
            if step == 0 { return JamHit(velocity: 1, length: [2, 3, 3, 4].randomElement(using: &generator)!) }
            guard generator.uniform() <= Self.bassWeights[step] * (0.4 + 1.1 * busy) else { return nil }
            if generator.uniform() < 0.18 { return JamHit(velocity: 0.35, length: 1, dead: true) }
            let velocity = 0.55 + 0.4 * generator.uniform()
            let tone = [0, 0, 1, 1, 2, 2, 3, 4, 5, 6].randomElement(using: &generator)!
            let length = [1, 1, 2, 2, 3].randomElement(using: &generator)!
            return JamHit(velocity: velocity, tone: tone, length: length, slide: generator.uniform() < 0.12)
        case .clav:
            guard generator.uniform() < Self.clavWeights[step] * (0.25 + busy) * thin else { return nil }
            let velocity = 0.5 + 0.45 * generator.uniform()
            let chop = thin < 1 ? 2 : [3, 3, 4].randomElement(using: &generator)!
            return JamHit(velocity: velocity, chop: chop, mute: generator.uniform() < 0.3, up: step % 2 == 0)
        case .keys:
            if step == 0 { return JamHit(velocity: 0.6 + 0.15 * generator.uniform(), length: 16) }
            guard [3, 6, 10, 11, 14].contains(step), generator.uniform() < busy * 0.28 else { return nil }
            return JamHit(velocity: 0.4 + 0.2 * generator.uniform(), length: 2 + Int(generator.uniform() * 3))
        case .guitar, .horn:
            return nil
        }
    }

    /// The hits Section: the band plays the figure's stabs together; the hats keep the eighths (jam.html:254-263).
    private func stab(_ layer: JamLayer, atStep step: Int, using generator: inout some RandomNumberGenerator)
        -> JamHit?
    {
        let on = hitsFigure.contains(step)
        let first = step == hitsFigure[0]
        switch layer {
        case .drums: return on ? JamHit(kick: 1, snare: 0.85) : step % 2 == 0 ? JamHit(hat: 0.35) : nil
        case .bass:
            guard on else { return nil }
            return JamHit(
                velocity: first ? 1 : 0.85, tone: first ? 0 : [0, 1].randomElement(using: &generator)!, length: 2)
        case .clav: return on ? JamHit(velocity: 0.95, chop: 4) : nil
        case .keys: return on ? JamHit(velocity: 0.8, length: 2) : nil
        case .guitar, .horn: return nil
        }
    }

    /// A fill of snare, toms or both that rises to the bar's end; below energy 0.5 it skips most off-beats
    /// (jam.html:351-360).
    func makeFill(from start: Int, using generator: inout some RandomNumberGenerator) -> JamFill {
        let kind = ["snare", "toms", "mix"].randomElement(using: &generator)!
        let toms = ["tom-0", "tom-1", "tom-2"]
        var hits: [Int: JamFill.Hit] = [:]
        for step in start..<16 {
            if energy <= 0.5, step % 2 == 1, generator.uniform() < 0.7 { continue }
            let progress = Double(step - start) / Double(16 - start)
            let voice =
                switch kind {
                case "snare": "snare"
                case "toms": toms[min(2, Int(progress * 3))]
                default: step % 2 == 1 ? "snare" : (toms + ["snare"]).randomElement(using: &generator)!
                }
            hits[step] = JamFill.Hit(voice: voice, velocity: 0.45 + 0.5 * progress)
        }
        return JamFill(start: start, hits: hits)
    }

    /// The bar's bass notes: the pattern on the chord, the walk into the next Section and the lead-in from a
    /// semitone away into a new chord (jam.html:541-547). Each note rings until the next one, the walk and the
    /// lead-in included.
    mutating func planBassLine(walk: [Int: Int], using generator: inout some RandomNumberGenerator) {
        let chord = chord
        var line: [JamHit?] = (0..<16).map { step in
            if let midi = walk[step] { return JamHit(velocity: 0.7 + 0.08 * Double(step - 13), length: 1, midi: midi) }
            guard var hit = hit(.bass, atStep: step) else { return nil }
            hit.midi = chord.root + (hit.dead ? 12 : chord.quality.bassTones[hit.tone])
            return hit
        }
        let next = nextChord
        if walk[15] == nil, sectionID != "hits", next.root != chord.root, generator.uniform() < 0.45 {
            line[15] = JamHit(velocity: 0.75, length: 1, midi: next.root + [-1, 1].randomElement(using: &generator)!)
        }
        Self.ringUntilTheNextNote(&line)
        bassLine = line
    }

    /// The notes of one step. `times` holds the swung time of each step of the bar and of the next bar's line. Each
    /// player's notes sit off the step by its feel, its push and its jitter (jam.html:706-713).
    mutating func notes(
        atStep step: Int, times: [Double], using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        var notes: [Note] = []
        for layer in JamLayer.allCases where active.contains(layer) {
            let at = times[step] + layer.feel + push[layer, default: 0] + Self.gauss(&generator) * layer.jitter
            switch layer {
            case .drums: notes += drumNotes(atStep: step, at: at, times: times, using: &generator)
            case .bass: notes += bassNotes(atStep: step, at: at, times: times, using: &generator)
            case .clav: notes += clavNotes(atStep: step, at: at, using: &generator)
            case .keys: notes += keysNotes(atStep: step, at: at, times: times, using: &generator)
            case .guitar, .horn: notes += leadNotes(layer, atStep: step, at: at, times: times, using: &generator)
            }
        }
        return notes
    }

    /// A velocity from 0.9 to 1.1 times (jam.html:164).
    static func humanize(_ generator: inout some RandomNumberGenerator) -> Double {
        0.9 + generator.uniform() * 0.2
    }

    /// The crash, the fill or the pattern (jam.html:521-540). The level follows the energy, the heat, the soloist's
    /// rest, the bar of the phrase and the settle.
    private mutating func drumNotes(
        atStep step: Int, at: Double, times: [Double], using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        let dyn =
            (0.72 + 0.4 * energy + 0.12 * heat) * (dropBack ? 0.75 : 1) * (1 + 0.03 * Double(sectionBar % 4))
            * (1 - 0.35 * mood.settle)  // jam.html:523
        var notes: [Note] = []
        func add(_ voice: String, _ level: Double, at time: Double, release: Double? = nil) {
            notes.append(
                Note(layer: "drums", voice: voice, midi: nil, velocity: level * dyn, time: time, release: release))
        }
        if step == 0, crash {  // jam.html:525
            add("crash", 0.8, at: at)
            crash = false
        }
        if let fill, step >= fill.start {
            if let hit = fill.hits[step] { add(hit.voice, hit.velocity * Self.humanize(&generator), at: at) }
            if step == fill.start, let kick = hit(.drums, atStep: step)?.kick, kick > 0 {
                add("kick", kick * Self.humanize(&generator), at: at)
            }
            return notes
        }
        guard let hit = hit(.drums, atStep: step) else { return notes }
        if hit.kick > 0 { add("kick", hit.kick * Self.humanize(&generator), at: at) }
        if hit.snare > 0 {  // The backbeat sits 7 ms behind; a cross-stick below energy 0.32 (jam.html:534-537).
            let ghost = hit.snare < 0.5
            let voice = !ghost && energy < 0.32 ? "rim" : "snare"
            add(voice, hit.snare * Self.humanize(&generator), at: at + (ghost ? 0 : 0.007))
        }
        if playsHat(atStep: step) {  // A new hat closes an open one (jam.html:443).
            let release = hit.openHat ? nextHatTime(after: step, times: times) : nil
            add(hit.openHat ? "hat-open" : "hat", hit.hat * Self.humanize(&generator), at: at, release: release)
        }
        return notes
    }

    /// The pattern has a hat on the step, and the band does not drop back on an off-beat (jam.html:538).
    private func playsHat(atStep step: Int) -> Bool {
        (hit(.drums, atStep: step)?.hat ?? 0) > 0 && !(dropBack && step % 2 == 1)
    }

    /// The nominal time of the next hat that plays in the bar, or of the next bar's line. A fill stops the hats.
    private func nextHatTime(after step: Int, times: [Double]) -> Double {
        let end = fill?.start ?? 16
        let next = (step + 1..<max(end, step + 1)).first { playsHat(atStep: $0) } ?? 16
        return times[next]
    }

    /// A bass note in the voice whose low-pass is nearest `260 + 700 v + 500 energy` (jam.html:460); a dead note and
    /// a slide have their own voice. A dead note rings out (jam.html:464).
    private func bassNotes(
        atStep step: Int, at: Double, times: [Double], using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        guard let line = bassLine[step] else { return [] }
        let dyn = (0.75 + 0.35 * energy) * (dropBack ? 0.85 : 1)  // jam.html:550
        let velocity = line.velocity * dyn * Self.humanize(&generator)
        let stepSeconds = (times[16] - times[0]) / 16
        let held = Double(line.length) * stepSeconds * 0.92  // jam.html:551
        let voice: String
        if line.dead {
            voice = "bass-dead"
        } else if line.slide {
            voice = "bass-slide"
        } else {
            let cutoff = 260 + 700 * velocity + 500 * energy
            let nearest = Self.bassCutoffs.indices.min {
                abs(Self.bassCutoffs[$0] - cutoff) < abs(Self.bassCutoffs[$1] - cutoff)
            }!
            voice = "bass-b\(nearest)"
        }
        let release = line.dead ? nil : at + held + Self.bassTail - Self.releaseFade
        return [Note(layer: "bass", voice: voice, midi: line.midi, velocity: velocity, time: at, release: release)]
    }

    /// The top notes of the voicing an octave up, 5 ms apart, up or down; a chop rings out. While the soloist rests,
    /// the clav skips half its chops and plays softer (jam.html:554-560).
    private func clavNotes(atStep step: Int, at: Double, using generator: inout some RandomNumberGenerator) -> [Note] {
        guard let hit = hit(.clav, atStep: step), !(dropBack && generator.uniform() < 0.5) else { return [] }
        let dyn = (0.7 + 0.35 * energy) * (dropBack ? 0.8 : 1)
        let voicing = chord.voicing.suffix(hit.chop).map { $0 + 12 }
        return (hit.up ? voicing : voicing.reversed()).enumerated().map { index, midi in
            Note(
                layer: "clav", voice: hit.mute ? "clav-mute" : "clav", midi: midi,
                velocity: hit.velocity * dyn * Self.humanize(&generator), time: at + Double(index) * 0.005,
                release: nil)
        }
    }

    /// The voicing as a loose roll, with the root two octaves up in simmer, held for the hit's length
    /// (jam.html:561-567). The velocity is the prototype's `v`; the tremolo's base gain of 0.82 is in the recordings.
    private func keysNotes(
        atStep step: Int, at: Double, times: [Double], using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        guard let hit = hit(.keys, atStep: step) else { return [] }
        let dyn = (0.7 + 0.35 * energy) * (dropBack ? 0.8 : 1) * (sectionID == "solo" ? 0.8 : 1)  // jam.html:564
        let chord = chord
        let pitches = sectionID == "simmer" ? [chord.root + 24] + chord.voicing : chord.voicing
        let held = Double(hit.length) * (times[16] - times[0]) / 16
        return pitches.enumerated().map { index, midi in
            let start = at + Double(index) * (0.006 + 0.01 * generator.uniform())
            let velocity = hit.velocity * dyn * Self.humanize(&generator)
            return Note(
                layer: "keys", voice: "keys", midi: midi, velocity: velocity, time: start,
                release: start + held + Self.keysTail - Self.releaseFade)
        }
    }
}
