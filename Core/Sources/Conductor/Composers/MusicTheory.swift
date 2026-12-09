import Foundation

/// A chord quality and the tones the keys play above its root. The voicings are rootless: the bass plays the root.
enum ChordQuality: Sendable {
    case major9, sixNine, minor9, minor11, minor6, dominant9, dominant13, sevenFlat9, halfDiminished, sevenSharp11

    /// Semitones above the root (lofi.html:163).
    var tones: [Int] {
        switch self {
        case .major9: [4, 7, 11, 14]
        case .sixNine: [4, 7, 9, 14]
        case .minor9: [3, 7, 10, 14]
        case .minor11: [3, 5, 10, 14]
        case .minor6: [3, 7, 9, 14]
        case .dominant9: [4, 7, 10, 14]
        case .dominant13: [4, 9, 10, 14]
        case .sevenFlat9: [4, 7, 10, 13]
        case .halfDiminished: [0, 3, 6, 10]
        case .sevenSharp11: [4, 6, 10, 14]  // lounge.html:165
        }
    }
}

/// A chord as a pitch class from 0 (C) to 11 and a quality.
struct Chord: Equatable, Sendable {
    var root: Int
    var quality: ChordQuality
}

/// Scales, voicings and MIDI helpers that composers share.
enum MusicTheory {
    /// The value `amount` of the way from `from` to `to`, as the prototypes' `lerp`.
    static func lerp(_ from: Double, _ to: Double, _ amount: Double) -> Double { from + (to - from) * amount }

    /// The pitch class of a MIDI note or an interval, from 0 to 11.
    static func pitchClass(_ value: Int) -> Int { ((value % 12) + 12) % 12 }

    /// The MIDI notes in `range` whose interval above `key` is one of `intervals`.
    static func scale(key: Int, intervals: [Int], in range: ClosedRange<Int>) -> [Int] {
        range.filter { intervals.contains(pitchClass($0 - key)) }
    }

    /// The index of the note nearest `midi`. A tie goes to the lower index (kalimba.html:307-311).
    static func nearestIndex(of midi: Int, in notes: [Int]) -> Int {
        notes.indices.min { (abs(notes[$0] - midi), $0) < (abs(notes[$1] - midi), $1) }!
    }

    /// The index nearest `index` whose note is the key's root or fifth, the lower one first; `index` when there is
    /// none (kalimba.html:306, 312-315).
    static func homeIndex(near index: Int, in notes: [Int], key: Int) -> Int {
        for distance in notes.indices {
            for candidate in [index - distance, index + distance]
            where notes.indices.contains(candidate) && [0, 7].contains(pitchClass(notes[candidate] - key)) {
                return candidate
            }
        }
        return index
    }

    /// The lowest note at or above `low` that has the pitch class of `root`.
    static func lowest(_ root: Int, from low: Int) -> Int { low + pitchClass(root - low) }

    /// A four-note voicing of the chord in `range`: the close or drop-2 voicing that moves the least from `previous`,
    /// kept near the middle of the range, with a little randomness so the choice is not always the same
    /// (lofi.html:180).
    static func voicing(
        of chord: Chord, after previous: [Int]?, in range: ClosedRange<Int>,
        using generator: inout some RandomNumberGenerator
    ) -> [Int] {
        let classes = chord.quality.tones.map { pitchClass(chord.root + $0) }
        let middle = Double(range.lowerBound + range.upperBound) / 2
        var best: [Int] = []
        var bestCost = Double.infinity
        for base in range.lowerBound..<range.lowerBound + 12 {
            let close = classes.map { lowest($0, from: base) }.sorted()
            for voicing in [close, drop2(close)]
            where voicing.first! >= range.lowerBound && voicing.last! <= range.upperBound {
                let centre = abs(Double(voicing.first! + voicing.last!) / 2 - middle)
                let movement = previous.map { zip(voicing, $0).reduce(0) { $0 + abs($1.0 - $1.1) } } ?? 0
                let cost = Double(movement) + 0.4 * centre + .random(in: 0..<0.6, using: &generator)
                if cost < bestCost {
                    bestCost = cost
                    best = voicing
                }
            }
        }
        return best
    }

    /// The third note of a close voicing dropped an octave (lofi.html:178).
    static func drop2(_ close: [Int]) -> [Int] {
        [close[2] - 12, close[0], close[1], close[3]].sorted()
    }
}

/// A five-note scale as semitones above its root (kalimba.html:151-157).
enum Pentatonic: CaseIterable, Sendable {
    case major, minor, yo, suspended, hirajoshi

    var steps: [Int] {
        switch self {
        case .major: [0, 2, 4, 7, 9]
        case .minor: [0, 3, 5, 7, 10]
        case .yo: [0, 2, 5, 7, 9]
        case .suspended: [0, 2, 5, 7, 10]
        case .hirajoshi: [0, 2, 3, 7, 8]
        }
    }
}
