import Foundation

extension DriftComposer {
    /// One shimmer partial: its pitch, its pan and when it next decides whether to glint (295-298).
    struct ShimmerPartial: Equatable, Sendable {
        var midi: Int
        var pan: Double
        var decidesAt: Double
    }

    /// The prototype's Sparkle at its default. In the app Sparkle sets the shimmer's level (design decision 7), so the
    /// glints come as often as at the default: a glint with chance 0.2 + 0.7 × 0.5 = 0.55, every 3 to 9 s times
    /// `lerp(1.4, 0.6, 0.5)`, which is 1 (414-416).
    static let glintChance = 0.2 + 0.7 * 0.5
    static let glintGapScale = MusicTheory.lerp(1.4, 0.6, 0.5)

    /// Five held pad notes at `root + 12 + interval` of the chord's voicing, with velocity `1 − interval / 40`
    /// (266-270). The file holds both detuned saws of a pitch, so each note pans 0.45 to a random side, the middle of
    /// the prototype's 0.2 to 0.7. The fade of the stack's future change is drawn now (364).
    mutating func startPads(at time: Double, fadeIn: Double, using generator: inout some RandomNumberGenerator) {
        padFade = (14 + 12 * generator.uniform()) * mood.slow
        for interval in chord.quality.pad {
            pending.append(
                Note(
                    layer: "pad", voice: "pad", midi: chord.root + 12 + interval, velocity: 1 - Double(interval) / 40,
                    time: time, release: nil, pan: generator.uniform() < 0.5 ? -0.45 : 0.45,
                    hold: Hold(fadeIn: fadeIn, fadeOut: padFade)))
        }
    }

    /// The drone's root and fifth on the chord's root as two held notes (277-288). The file's MIDI note is the root
    /// for both; the fifth plays above it. Each has velocity 0.85, the prototype's breath gain, which the files leave
    /// out; the Scene file's tremolo makes the breath's swing. The drone's Amount sets the fifth's gain. The pair
    /// fades out over 1.3 times the fade of the pad stack it starts with (365, 369).
    mutating func startDrone(at time: Double, fadeIn: Double) {
        droneFade = padFade * 1.3
        for voice in ["drone", "fifth"] {
            pending.append(
                Note(
                    layer: "drone", voice: voice, midi: chord.root, velocity: 0.85, time: time, release: nil,
                    hold: Hold(fadeIn: fadeIn, fadeOut: droneFade)))
        }
    }

    /// The chord's shimmer partials: one per pitch class of the voicing from `root + 48` up, then `root + 60`, each
    /// panned up to 0.85 to a side, and each deciding first within 3 s (293-298).
    mutating func startShimmer(at time: Double, using generator: inout some RandomNumberGenerator) {
        var pitches: [Int] = []
        for interval in chord.quality.pad where !pitches.contains(chord.root + 48 + interval % 12) {
            pitches.append(chord.root + 48 + interval % 12)
        }
        partials = (pitches + [chord.root + 60]).map { midi in
            let pan = (generator.uniform() * 2 - 1) * 0.85
            return ShimmerPartial(midi: midi, pan: pan, decidesAt: time + 3 * generator.uniform())
        }
    }

    /// A partial decides whether to glint (413-417). A glint is a held note with velocity `0.3 + 0.7R`, released at
    /// the partial's next decision. The prototype glides the partial's gain with a time constant of 1.5 to 4 s, which
    /// is a `Hold` fade of three times that, the same in and out. A glint still sounding when the chord changes fades
    /// out with the chord instead, over the change's pad fade, as the old shimmer group does (368): the layer's release
    /// at the change comes before its own.
    mutating func decideGlint(of index: Int, at time: Double, using generator: inout some RandomNumberGenerator) {
        let on = generator.uniform() < Self.glintChance
        let velocity = on ? 0.3 + 0.7 * generator.uniform() : 0
        let fade = 3 * (1.5 + 2.5 * generator.uniform())
        let next = time + (3 + 6 * generator.uniform()) * Self.glintGapScale
        let partial = partials[index]
        if on {
            pending.append(
                Note(
                    layer: "shimmer", voice: "shimmer", midi: partial.midi, velocity: velocity, time: time,
                    release: next, pan: partial.pan,
                    hold: Hold(fadeIn: fade, fadeOut: next > chordAt ? padFade : fade)))
        }
        partials[index].decidesAt = next
    }

    /// The bell pitches: the chord's pentatonic from `root + 36` to `root + 58` (319-323).
    var bellNotes: [Int] {
        MusicTheory.scale(key: chord.root, intervals: chord.quality.scale, in: chord.root + 36...chord.root + 58)
    }

    /// Bells per minute: 0.5 to 20 from How often, more with energy, scaled by the Section as far as the Purpose lets
    /// it, and down to 15% as Sleep settles (324-328).
    var bellRate: Double {
        let perMinute = 0.5 * pow(40, amount("bells"))
        let section = 1 + (rule.bells - 1) * purposeScale
        return perMinute * (0.3 + 1.4 * energy) * section * (1 - 0.85 * mood.settle)
    }

    /// One bell, or with chance `0.22 × (1 − settle)` a run of 2 to 4 that steps one way from it (330-345). The
    /// index walks on `bellNotes`. The run shares a pan and a Distance offset of `(R − 0.5) × 0.4 + 0.3 × settle`,
    /// on top of the Element's Distance. Returns the gap to the next bell: the run's length and an exponential draw
    /// on the rate, at least 0.4 s.
    mutating func fireBell(at time: Double, using generator: inout some RandomNumberGenerator) -> Double {
        let notes = bellNotes
        let settle = mood.settle
        let top = notes.count - 1
        bellIndex = min(max(bellIndex + [-2, -1, 0, 1, 2, -3, 3].randomElement(using: &generator)!, 0), top)
        let pan = (generator.uniform() * 2 - 1) * 0.8
        let distance = (generator.uniform() - 0.5) * 0.4 + 0.3 * settle
        let length = generator.uniform() < 0.22 * (1 - settle) ? 2 + Int(generator.uniform() * 3) : 1
        let direction = [-1, 1].randomElement(using: &generator)!
        var offset = 0.0
        for step in 0..<length {
            let velocity = (step == 0 ? 0.8 : 0.55) * (0.7 + 0.3 * generator.uniform()) * (1 - 0.4 * settle)
            pending.append(
                Note(
                    layer: "bells", voice: "bell", midi: notes[min(max(bellIndex + direction * step, 0), top)],
                    velocity: velocity, time: time + offset, release: nil,
                    pan: min(max(pan + (generator.uniform() - 0.5) * 0.2, -1), 1), distanceOffset: distance))
            offset += 0.25 + 0.45 * generator.uniform()
        }
        return offset + max(0.4, -log(1 - generator.uniform()) * 60 / max(0.05, bellRate))
    }
}

/// A chord: the drone root, from 33 to 44, and a quality (157).
struct DriftChord: Equatable, Sendable {
    var root: Int
    var quality: DriftQuality
}

/// A chord quality: the pad voicing above the pad root and the pentatonic the bells use over it (150-156).
enum DriftQuality: CaseIterable, Sendable {
    case sus2, add9, maj7, m9, m11

    var pad: [Int] {
        switch self {
        case .sus2: [0, 7, 12, 14, 19]
        case .add9: [0, 7, 14, 16, 19]
        case .maj7: [0, 7, 11, 14, 16]
        case .m9: [0, 7, 10, 14, 15]
        case .m11: [0, 7, 10, 15, 17]
        }
    }

    var scale: [Int] {
        switch self {
        case .sus2: [0, 2, 5, 7, 9]
        case .add9, .maj7: [0, 2, 4, 7, 9]
        case .m9, .m11: [0, 3, 5, 7, 10]
        }
    }
}

/// What a Section does to the music (169-174): its energy, how often the bells ring and each layer's level offset in
/// dB. An unknown Section plays as rising.
struct DriftSectionRule: Sendable {
    var energy: Double
    var bells: Double
    var db: [String: Double]

    init(id: String) {
        switch id {
        case "open": (energy, bells, db) = (0.8, 1.4, ["drone": -3])
        case "deep": (energy, bells, db) = (0.35, 0.5, ["pad": -4, "drone": 3, "bells": -6, "shimmer": -30])
        case "still": (energy, bells, db) = (0.12, 0.3, ["pad": -8, "drone": -1, "bells": -6, "shimmer": -14])
        default: (energy, bells, db) = (0.6, 0.7, ["drone": -2, "bells": -4, "shimmer": -6])
        }
    }
}
