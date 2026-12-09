import Foundation

/// Composes Drift as `prototypes/music/drift.html` does: one chord at a time as held pads over a held drone and its
/// fifth, a shimmer whose partials glint on their own, and bells from the chord's pentatonic, alone or in short runs.
/// A chord change fades one stack over the other. All times are seconds on the window; the clock's tempo is not used.
/// Each rule cites the prototype line it follows. The layers' level wiggle (line 403) is the engine's level movement.
/// The Scene file's settle fade of each layer stands in for both Sleep fades: the layer's own (`SLEEP_DB`, lines 181
/// and 401) and the −9 dB fade of the whole bus (line 406).
public struct DriftComposer: Composer {
    /// The chord that sounds. The root is the drone note, from A1 (33) to G♯2 (44) (157).
    var chord = DriftChord(root: 38, quality: .sus2)
    /// From 0 to 1. It eases toward the Section's energy and sets the bells' rate and the pad's low-pass.
    var energy = 0.4
    private(set) var sectionID: String?
    var rule = DriftSectionRule(id: "rising")
    var mood = Mood()
    /// When the chord changes next (370).
    var chordAt = 0.0
    /// The planned notes that have not come out yet.
    var pending: [Note] = []
    /// When the next bell, or run of bells, rings, and where the bells walk on `bellNotes` (189).
    var nextBellAt = 0.0
    var bellIndex = 4
    /// The shimmer partials of the chord that sounds (292-299).
    var partials: [ShimmerPartial] = []
    /// The level offset of each layer in dB, eased toward the Section's.
    var layerDb: [String: Double] = [:]
    /// The pad's low-pass in Hz and where it is heading.
    var padTone = 1000.0
    private var padToneTarget = 1000.0
    private var padMovesAt = 0.0
    /// The fade over which the current pad stack goes out and the next one comes in, drawn when the stack starts. The
    /// first chord fades in over 6 s (364).
    var padFade = 6.0
    /// The same for the drone pair: 1.3 times the pad fade of the chord that started it (365, 369).
    var droneFade = 6.0 * 1.3
    private var controlAt = 0.0
    private var bellAmount: Double?
    private var releases: [HeldRelease] = []

    public init() {}

    /// What the conductor tells the composer each window.
    struct Mood {
        var purpose = Purpose.relax
        var settle = 0.0
        var amounts: [String: Double] = [:]
        /// The Purpose's `slow` (177-179).
        var slow = 1.0
    }

    /// The layers, and the Amount of each in the prototype (161-164). The Pads have no Amount in the app.
    static let layers = ["pad": padMovement, "drone": 0.5, "bells": 0.4, "shimmer": 0.5]

    /// Each layer's gain on top of its Volume: the prototype's `vol² × gain` (160-165, 237) times the bus gain 2
    /// (209). The rendered files leave both out. The conductor folds it into the layer's level, which goes above 1: a
    /// voice level of 4 measured +12.04 dB on macOS and on the iOS simulator, with no clamp. The note velocities stay
    /// as they are, so that each bell picks its recording by its own velocity.
    static let layerGains = ["pad": 4 * 2.0, "drone": 0.7 * 2, "bells": 5 * 2.0, "shimmer": 6 * 2.0]

    /// The pad filter wanders at the prototype's default Movement, the Pads' Amount there (design decision 7).
    static let padMovement = 0.45

    /// The control step runs this often (424).
    static let controlSeconds = 0.25

    public mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        mood = Mood(
            purpose: context.purpose, settle: context.settle, amounts: context.amounts, slow: context.sectionScale)
        let window = context.window
        if sectionID == nil {
            start(context.section, at: window.lowerBound, using: &generator)
        } else if context.section.id != sectionID {
            adopt(context.section)
        }
        controlAt = max(controlAt, window.lowerBound)
        if nextBellAt < window.lowerBound { nextBellAt = window.lowerBound + 0.2 }  // 347
        if bellAmount != amount("bells") {  // A new How often brings the next bell closer (489).
            if bellAmount != nil { nextBellAt = min(nextBellAt, controlAt + 60 / bellRate) }
            bellAmount = amount("bells")
        }
        // The control steps and the bells go in time order, so that they draw the same numbers whatever the window.
        while min(controlAt, nextBellAt) < window.upperBound {
            if controlAt <= nextBellAt {
                control(at: controlAt, using: &generator)
                controlAt += Self.controlSeconds
            } else {
                nextBellAt += fireBell(at: nextBellAt, using: &generator)
            }
        }
        let notes = pending.filter { $0.time < window.upperBound }.map { note in
            var note = note
            note.time = max(note.time, window.lowerBound)
            return note
        }
        pending.removeAll { $0.time < window.upperBound }
        defer { releases = [] }
        return ComposerOutput(
            notes: notes.sorted { $0.time < $1.time }, busTone: 18000 * pow(0.09, mood.settle),  // 405
            tones: ["pad": padTone], gains: gains,
            releases: releases.map { HeldRelease(layer: $0.layer, time: max($0.time, window.lowerBound)) })
    }

    /// Sleep plays deep, then still once in deep or still, and stays there (376). Relax and Focus leave the pick to
    /// the conductor, whose candidates follow the Section's next list and the Purpose (378-380).
    public func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        guard purpose == .sleep else { return nil }
        return section == "deep" || section == "still" ? "still" : "deep"
    }

    /// The bells walk from a new place, and the numbers drawn after the Remix differ, so the chords that follow do
    /// too. The chord that sounds stays, with its pads, drone and shimmer.
    public mutating func remix(using generator: inout some RandomNumberGenerator) {
        bellIndex = Int(generator.uniform() * Double(bellNotes.count))
    }

    /// The layer's Amount, or the prototype's when the conductor gives none.
    func amount(_ layer: String) -> Double { mood.amounts[layer] ?? Self.layers[layer]! }

    /// How far the Purpose lets the Section move the music (177-179).
    var purposeScale: Double {
        switch mood.purpose {
        case .relax: 1
        case .focus: 0.4
        case .sleep: 0.7
        }
    }

    /// How far the pad's low-pass wanders (177-179).
    private var purposeMove: Double {
        switch mood.purpose {
        case .relax: 1
        case .focus: 0.5
        case .sleep: 0.6
        }
    }

    /// The first window: 0.7 times the start Section's energy, the first chord with a 6 s fade-in, and the first bell
    /// 8 s later (505-510).
    private mutating func start(_ section: Section, at time: Double, using generator: inout some RandomNumberGenerator)
    {
        adopt(section)
        energy = rule.energy * 0.7
        controlAt = time
        padTone = min(max(padCut, 80), 8000)
        padToneTarget = padTone
        changeChord(to: chord, at: time, first: true, using: &generator)
        nextBellAt = time + 8
    }

    private mutating func adopt(_ section: Section) {
        sectionID = section.id
        rule = DriftSectionRule(id: section.id)
        rule.energy = section.energy ?? rule.energy
    }

    /// Fades the pads and the shimmer over to the chord, and the drone too when the root moves (363-372). The old
    /// stacks fade out over the fade drawn when they started, and the new ones fade in over the same time.
    mutating func changeChord(
        to next: DriftChord, at time: Double, first: Bool, using generator: inout some RandomNumberGenerator
    ) {
        let rootMoved = first || next.root != chord.root
        let padFadeIn = padFade
        let droneFadeIn = droneFade
        if !first {
            releases += ["pad", "shimmer"].map { HeldRelease(layer: $0, time: time) }
            if rootMoved { releases.append(HeldRelease(layer: "drone", time: time)) }
        }
        chord = next
        startPads(at: time, fadeIn: padFadeIn, using: &generator)
        startShimmer(at: time, using: &generator)
        if rootMoved { startDrone(at: time, fadeIn: droneFadeIn) }
        chordAt = time + (120 + 120 * generator.uniform()) * mood.slow * (1 + 2 * mood.settle)
        padMovesAt = time  // The new pad stack's filter moves on the next step (265).
    }

    /// The next chord: in Relax a new quality (0.35) or a root move by a fourth, fifth, tone or minor third with any
    /// quality; in Focus and Sleep a new quality (0.6) or a fourth or fifth with any quality. The root stays from 33 to
    /// 44 (355-362).
    func nextChord(using generator: inout some RandomNumberGenerator) -> DriftChord {
        let small = mood.purpose != .relax
        if generator.uniform() < (small ? 0.6 : 0.35) {
            let others = DriftQuality.allCases.filter { $0 != chord.quality }
            return DriftChord(root: chord.root, quality: others.randomElement(using: &generator)!)
        }
        let moves = small ? [5, -5, 7, -7] : [5, -5, 7, -7, 2, -2, 3, -3]
        var root = chord.root + moves.randomElement(using: &generator)!
        while root > 44 { root -= 12 }
        while root < 33 { root += 12 }
        return DriftChord(root: root, quality: DriftQuality.allCases.randomElement(using: &generator)!)
    }

    /// One control step (387-417): the chord changes when its time has passed; the energy eases toward the Section's
    /// with a 20 s time constant and never rises in Sleep; each layer's level offset eases toward the Section's with
    /// 6 s; the pad's low-pass wanders; and each shimmer partial decides when its time comes whether to glint.
    private mutating func control(at time: Double, using generator: inout some RandomNumberGenerator) {
        let settle = mood.settle
        if time > chordAt { changeChord(to: nextChord(using: &generator), at: time, first: false, using: &generator) }
        var target = min(max(0.5 + (rule.energy - 0.5) * purposeScale - 0.3 * settle, 0), 1)
        if mood.purpose == .sleep { target = min(target, energy) }
        energy += (target - energy) * (1 - exp(-Self.controlSeconds / 20))
        for layer in Self.layers.keys {
            let db = (rule.db[layer] ?? 0) * purposeScale
            layerDb[layer, default: 0] += (db - layerDb[layer, default: 0]) * (1 - exp(-Self.controlSeconds / 6))
        }
        // The pad filter wanders at the prototype's default Movement (407-412).
        let movement = Self.padMovement
        let seconds = MusicTheory.lerp(8, 2, movement)
        if time >= padMovesAt {
            let span = (0.2 + 1.4 * movement) * purposeMove * (1 - 0.7 * settle)
            padToneTarget = min(max(padCut * pow(2, (2 * generator.uniform() - 1) * span), 80), 8000)
            padMovesAt = time + seconds * (1 + 2 * generator.uniform())
        }
        padTone += (padToneTarget - padTone) * (1 - exp(-Self.controlSeconds / seconds))
        for index in partials.indices where time >= partials[index].decidesAt {
            decideGlint(of: index, at: time, using: &generator)
        }
    }

    /// The pad's low-pass: brighter with energy, darker as Sleep settles (261).
    var padCut: Double { (220 + 1500 * pow(energy, 1.4)) * (1 - 0.6 * mood.settle) }

    /// The gain of each layer: its layer gain times its level offset, the shimmer's times Sparkle too (design
    /// decision 7: 1 at the default 0.5). The fifth's gain from the drone's Amount (233) goes on top of the drone's.
    private var gains: [LayerGain] {
        let sparkle = 0.4 + 1.2 * amount("shimmer")
        return Self.layers.keys.sorted().map { layer in
            LayerGain(
                layer: layer, voice: nil,
                gain: Self.layerGains[layer]! * pow(10, layerDb[layer, default: 0] / 20)
                    * (layer == "shimmer" ? sparkle : 1))
        } + [LayerGain(layer: "drone", voice: "fifth", gain: 1.4 * amount("drone"))]
    }
}
