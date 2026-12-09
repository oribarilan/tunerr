import Foundation

/// Composes Kalimba as `prototypes/music/kalimba.html` does: pentatonic phrases that come to rest on the root or the
/// fifth, an answer an octave up from the other side, low tines, and a pad of four held notes that fades to a new stack
/// on each key change, under a low-pass that breathes. Each rule cites the prototype line it follows. The layers'
/// level wiggle (line 428) is the engine's level movement. The Scene file's settle fade of each layer stands in for
/// both Sleep fades: the layer's own (line 426) and the −8 dB fade of the whole bus (line 431).
public struct KalimbaComposer: Composer {
    /// The key of the next phrase. Remix keeps it.
    var key = KalimbaKey(root: 62, scale: .major)  // 158
    /// From 0 to 1. It eases toward the Section's energy and sets the phrases' length, rests and tempo.
    var energy = 0.3
    /// The id of the Section that the phrases follow. It changes on the first phrase after the conductor's Section
    /// changes.
    private(set) var sectionID: String?
    /// When the next phrase starts.
    var nextPhraseAt = 0.0
    /// The planned notes that have not come out yet.
    var pending: [Note] = []
    var mood = Mood()
    var melody = Melody()
    var rule = KalimbaSectionRule(id: "sparse")
    private var sectionEnergy = 0.3
    /// The conductor's new Section, which the next phrase starts. A Section that a Remix started keeps the key.
    private var upcoming: (section: Section, changesKey: Bool)?
    /// A Remix came before this window: the next phrase starts soon, and a new Section keeps the key.
    private var remixed = false
    private var controlAt = 0.0
    /// The level offset of each layer in dB, eased toward the Section's.
    private var layerDb: [String: Double] = [:]
    /// The pad's low-pass in Hz and where it is heading.
    private var glow = 1000.0
    private var glowTarget = 1000.0
    private var glowSeconds = 4.0
    private var glowMovesAt = 0.0
    private var glowAmount: Double?
    /// The fade over which the current pad stack goes out and the next one comes in, drawn when the stack starts.
    private var padFade = 6.0
    private var releases: [HeldRelease] = []

    public init() {}

    /// What the conductor tells the composer each window.
    struct Mood {
        var purpose = Purpose.relax
        var settle = 0.0
        var amounts: [String: Double] = [:]
        /// The Purpose's `slow` (178-182).
        var slow = 1.0
        /// The clock, whose tempo is the Tempo Dial's base tempo.
        var clock = MusicClock(bpm: 72, stepsPerBeat: 1, beatsPerBar: 4, swing: 0, startTime: 0)
    }

    /// Where the melody walks and which side it plays from (190).
    struct Melody {
        var index = 4
        var direction = 1
        var last: [PhraseNote]?
        var side = -1.0
    }

    /// The layers, and the Amount of each in the prototype (162-165).
    static let layers = ["kalimba": 0.5, "answer": 0.45, "low": 0.4, "pad": 0.4]

    /// Each layer's gain on top of its Volume: the prototype's `vol² × gain` (161-166, 240) times the bus gain 1.4
    /// (211). The rendered files leave both out. The conductor folds it into the layer's level, which goes above 1: a
    /// voice level of 4 measured +12.04 dB on macOS and on the iOS simulator, with no clamp.
    static let layerGains = ["kalimba": 3 * 1.4, "answer": 5 * 1.4, "low": 7 * 1.4, "pad": 4 * 1.4]

    public mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        mood = Mood(
            purpose: context.purpose, settle: context.settle, amounts: context.amounts, slow: context.sectionScale,
            clock: context.clock)
        let window = context.window
        if sectionID == nil {
            start(context.section, at: window.lowerBound, using: &generator)
        } else {
            noteSection(context.section)
        }
        if remixed { nextPhraseAt = min(nextPhraseAt, window.lowerBound + 0.3) }
        remixed = false
        // After a clock jump, the next phrase starts soon after the window's start (442).
        if nextPhraseAt < window.lowerBound { nextPhraseAt = window.lowerBound + 0.3 }
        controlAt = max(controlAt, window.lowerBound)
        if glowAmount != amount("pad") {  // A new Glow moves the pad's low-pass at once (512).
            glowAmount = amount("pad")
            glowMovesAt = controlAt
        }
        // The control steps and the phrases go in time order, so that they draw the same numbers whatever the window.
        while min(controlAt, nextPhraseAt) < window.upperBound {
            if controlAt <= nextPhraseAt {
                control(at: controlAt, using: &generator)
                controlAt += Self.controlSeconds
            } else {
                planPhrase(at: nextPhraseAt, using: &generator)
            }
        }
        pending.removeAll { $0.time < window.lowerBound }
        let notes = pending.filter { $0.time < window.upperBound }.sorted { $0.time < $1.time }
        pending.removeAll { $0.time < window.upperBound }
        defer { releases = [] }
        return ComposerOutput(
            notes: notes, busTone: 18000 * pow(0.09, mood.settle),  // 430
            tones: ["pad": glow],
            gains: Self.layers.keys.sorted().map {
                LayerGain(layer: $0, voice: nil, gain: Self.layerGains[$0]! * pow(10, layerDb[$0, default: 0] / 20))
            },
            releases: releases)
    }

    /// Sleep plays sparse until the settle passes 0.5, then rest, and stays in rest (400). Relax and Focus leave the
    /// pick to the conductor, whose candidates follow the Section's next list and the Purpose (401-404).
    public func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        guard purpose == .sleep else { return nil }
        return settle > 0.5 || section == "rest" ? "rest" : "sparse"
    }

    /// New phrases soon, in the same key: the planned notes that have not come out are dropped, the motif is
    /// forgotten and the melody starts from a new place. The Section that the Remix starts keeps the key and the pad.
    public mutating func remix(using generator: inout some RandomNumberGenerator) {
        pending.removeAll()
        melody.last = nil
        melody.index = Int.random(in: key.notes(from: key.root, to: key.root + 24).indices, using: &generator)
        remixed = true
    }

    /// The beat in seconds: the Tempo Dial's tempo, 0.92 to 1.08 times as fast with the energy and up to 25% slower as
    /// Sleep settles (316).
    static func beat(bpm: Double, energy: Double, settle: Double) -> Double {
        60 / (bpm * (0.92 + 0.16 * energy) * (1 - 0.25 * settle))
    }

    /// The beat of a phrase that starts at `time`. The clock's step there gives the base tempo, so a phrase past a bar
    /// line where the tempo changes takes the new tempo, even when a window before that line plans it. The Scene file's
    /// swing must be 0: a swung clock has steps of two lengths, and one step would give a wrong tempo.
    func beat(at time: Double) -> Double {
        let clock = mood.clock
        let step = clock.step(atOrAfter: time)
        let stepSeconds = clock.time(ofStep: step + 1) - clock.time(ofStep: step)
        let bpm = 60 / (stepSeconds * Double(clock.stepsPerBeat))
        return Self.beat(bpm: bpm, energy: energy, settle: mood.settle)
    }

    /// The layer's Amount, or the prototype's when the conductor gives none.
    func amount(_ layer: String) -> Double { mood.amounts[layer] ?? Self.layers[layer]! }

    /// How far the Purpose lets the Section move the music, and how often the answer comes (178-182).
    var purposeScale: Double {
        switch mood.purpose {
        case .relax: 1
        case .focus: 0.4
        case .sleep: 0.7
        }
    }

    var purposeReact: Double { mood.purpose == .focus ? 0.5 : 1 }

    /// The control step runs this often (449).
    static let controlSeconds = 0.25

    /// The first window: the start Section's energy, the first pad with a 5 s fade-in and the first phrase 1.5 s
    /// later (527-531).
    private mutating func start(_ section: Section, at time: Double, using generator: inout some RandomNumberGenerator)
    {
        adopt(section)
        energy = sectionEnergy
        controlAt = time
        glow = min(max(padCut, 80), 6000)
        glowTarget = glow
        glowMovesAt = time
        startPad(at: time, fadeIn: 5, using: &generator)
        nextPhraseAt = time + 1.5
    }

    /// Keeps the conductor's Section for the next phrase, unless it is the one that plays.
    private mutating func noteSection(_ section: Section) {
        if section.id == sectionID {
            upcoming = nil
        } else if upcoming?.section.id != section.id {
            upcoming = (section, (upcoming?.changesKey ?? false) || !remixed)
        }
    }

    /// Starts the conductor's new Section, if there is one, at the next phrase: sometimes the other side, a new key
    /// and a new pad (408-412). Returns whether a Section started.
    mutating func startUpcomingSection(at time: Double, using generator: inout some RandomNumberGenerator) -> Bool {
        guard let upcoming else { return false }
        self.upcoming = nil
        adopt(upcoming.section)
        if generator.uniform() < 0.3 { melody.side = -melody.side }
        if upcoming.changesKey {
            key = nextKey(using: &generator)
            releases.append(HeldRelease(layer: "pad", time: time))
            startPad(at: time, fadeIn: padFade, using: &generator)
        }
        return true
    }

    private mutating func adopt(_ section: Section) {
        sectionID = section.id
        rule = KalimbaSectionRule(id: section.id)
        sectionEnergy = section.energy ?? rule.energy
    }

    /// The next key: in Relax a new scale (0.4) or a root move by a fourth, fifth, tone or minor third with any scale;
    /// in Focus and Sleep a new scale (0.6) or a fourth or fifth with the same scale. The root stays from G3 to F♯4,
    /// and only Relax gets hirajōshi (389-396).
    private func nextKey(using generator: inout some RandomNumberGenerator) -> KalimbaKey {
        let small = mood.purpose != .relax
        let scales: [Pentatonic] = [.major, .minor, .yo, .suspended] + (small ? [] : [.hirajoshi])
        if generator.uniform() < (small ? 0.6 : 0.4) {
            return KalimbaKey(
                root: key.root, scale: scales.filter { $0 != key.scale }.randomElement(using: &generator)!)
        }
        let moves = small ? [5, -5, 7, -7] : [5, -5, 7, -7, 2, -2, 3, -3]
        var root = key.root + moves.randomElement(using: &generator)!
        while root > 66 { root -= 12 }
        while root < 55 { root += 12 }
        return KalimbaKey(root: root, scale: small ? key.scale : scales.randomElement(using: &generator)!)
    }

    /// Four held notes on the key: the root two octaves and one octave down, the fifth below and one colour of the
    /// scale (284-285), each panned up to 0.25 to a side. The fade of the stack's future change is drawn now (412).
    private mutating func startPad(at time: Double, fadeIn: Double, using generator: inout some RandomNumberGenerator) {
        padFade = (6 + 4 * generator.uniform()) * mood.slow
        let colour = key.scale.steps[generator.uniform() < 0.5 ? 1 : 2]
        let root = key.root
        for (midi, velocity) in [(root - 24, 0.5), (root - 12, 1), (root - 5, 0.8), (root + colour, 0.5)] {
            pending.append(
                Note(
                    layer: "pad", voice: midi < root - 18 ? "pad-sine" : "pad-tri", midi: midi, velocity: velocity,
                    time: time, release: nil, pan: (2 * generator.uniform() - 1) * 0.25,
                    hold: Hold(fadeIn: fadeIn, fadeOut: padFade)))
        }
        glowMovesAt = min(glowMovesAt, time)
    }

    /// One control step (421-436): the energy eases toward the Section's with a 15 s time constant and never rises in
    /// Sleep; each layer's level offset eases toward the Section's with 5 s; the pad's low-pass heads for a new target
    /// around the Glow every 4 to 18 s.
    private mutating func control(at time: Double, using generator: inout some RandomNumberGenerator) {
        let settle = mood.settle
        var target = min(max(0.5 + (sectionEnergy - 0.5) * purposeScale - 0.3 * settle, 0), 1)
        if mood.purpose == .sleep { target = min(target, energy) }
        energy += (target - energy) * (1 - exp(-Self.controlSeconds / 15))
        for layer in Self.layers.keys {
            let db = (rule.db[layer] ?? 0) * purposeScale
            layerDb[layer, default: 0] += (db - layerDb[layer, default: 0]) * (1 - exp(-Self.controlSeconds / 5))
        }
        if time >= glowMovesAt {
            glowSeconds = 4 + 5 * generator.uniform()
            let move = pow(2, (2 * generator.uniform() - 1) * 0.5 * (1 - 0.6 * settle))
            glowTarget = min(max(padCut * move, 80), 6000)
            glowMovesAt = time + glowSeconds * (1 + generator.uniform())
        }
        glow += (glowTarget - glow) * (1 - exp(-Self.controlSeconds / glowSeconds))
    }

    /// The pad's low-pass from the Glow, brighter with energy, darker as Sleep settles (279).
    private var padCut: Double {
        (220 + 1400 * pow(amount("pad"), 1.5)) * (0.7 + 0.6 * energy) * (1 - 0.6 * mood.settle)
    }
}

/// A root, the lowest melody note, from G3 (55) to F♯4 (66), and a pentatonic scale on it (158).
struct KalimbaKey: Equatable, Sendable {
    var root: Int
    var scale: Pentatonic

    /// The notes of the scale from `low` to `high`.
    func notes(from low: Int, to high: Int) -> [Int] {
        MusicTheory.scale(key: root, intervals: scale.steps, in: low...high)
    }
}

/// What a Section does to the music (171-176): its energy, how often a phrase plays, how often the answer and the low
/// tines come in, each layer's level offset in dB, and whether the answer can be a canon.
struct KalimbaSectionRule: Sendable {
    var energy: Double
    var play: Double
    var answer: Double
    var low: Double
    var db: [String: Double]
    var canon = false

    init(id: String) {
        switch id {
        case "flowing": (energy, play, answer, low, db) = (0.6, 1, 1, 0.8, ["pad": -1])
        case "layered": (energy, play, answer, low, db, canon) = (0.85, 1, 1.6, 1, ["pad": 1], true)
        case "rest": (energy, play, answer, low, db) = (0.1, 0.3, 0, 0.3, ["kalimba": -3, "answer": -6, "pad": 2])
        default: (energy, play, answer, low, db) = (0.3, 1, 0.7, 0.5, [:])
        }
    }
}
