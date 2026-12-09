import Foundation

/// Composes Lofi as `prototypes/music/lofi.html` does: one chord per bar from six progressions in a random key, drums,
/// hats, keys, bass, a pentatonic melody motif and vinyl pops on a 16-step grid. Each rule cites the prototype line
/// it follows. The vinyl hiss and rumble are beds of the Scene file; the tape wobble and the filter sweeps of the
/// Section transitions are left out.
public struct LofiComposer: Composer {
    /// The key as a pitch class, chosen on the first window. Remix keeps it.
    private(set) var key: Int?
    /// The patterns of every layer except the melody, which comes from the motif bar by bar.
    var patterns: [LofiLayer: [LofiHit?]] = [:]
    /// From 0 to 1. It eases toward the Section's energy and pushes each layer's Amount up or down.
    private(set) var energy = 0.2

    var mood = Mood()
    var active: Set<LofiLayer> = []
    var melodyScale: [Int] = []
    var motif: [(step: Int, index: Int)] = []
    var motifPlays = 0
    var fillBar = false
    var progression: [Chord] = []
    var chordIndex = 0
    var voicing: [Int]?
    private var home = 0
    private var progressionIndex: Int?
    private var sectionID: String?
    private var sectionStartBar = 0
    private var sectionEnergy = 0.5
    private var nextBar = 0
    private var pending: [Note] = []
    private var amountsUsed: [LofiLayer: Double] = [:]

    public init() {}

    /// What the conductor tells the composer each window that the patterns depend on.
    struct Mood {
        var purpose = Purpose.relax
        var settle = 0.0
        var amounts: [String: Double] = [:]
    }

    public mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        mood = Mood(purpose: context.purpose, settle: context.settle, amounts: context.amounts)
        if key == nil { chooseKey(using: &generator) }
        regenerateWhenTheAmountChanged(using: &generator)
        let clock = context.clock
        let window = context.window
        // Each bar is composed when the window first reaches it; its notes wait until their window comes.
        nextBar = max(nextBar, clock.step(atOrAfter: window.lowerBound) / clock.stepsPerBar)
        while nextBar <= clock.bar + 1, clock.time(ofStep: nextBar * clock.stepsPerBar) < window.upperBound {
            composeBar(nextBar, context, using: &generator)
            nextBar += 1
        }
        // After a clock jump, the notes before the window are in the past.
        pending.removeAll { $0.time < window.lowerBound }
        let notes = pending.filter { $0.time < window.upperBound }.sorted { $0.time < $1.time }
        pending.removeAll { $0.time < window.upperBound }
        return ComposerOutput(notes: notes, busTone: busTone)
    }

    /// Sleep walks groove, breakdown and drift by thirds of the settle and never walks back up (lofi.html:473). Relax
    /// and Focus leave the pick to the conductor, whose candidates already follow the Purpose (lofi.html:474-475).
    public func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        guard purpose == .sleep else { return nil }
        let path = ["groove", "breakdown", "drift"]
        let here = path.firstIndex(of: section) ?? -1
        return path[max(here, min(2, Int(settle * 3)))]
    }

    /// New patterns and a new motif in the same key and progression: the prototype picks its key and its home
    /// progression once, when the page loads (lofi.html:167, 678).
    public mutating func remix(using generator: inout some RandomNumberGenerator) {
        for layer in LofiLayer.allCases { generate(layer, using: &generator) }
        newMotif(using: &generator)
    }

    /// The tape low-pass: brighter with energy, darker as Sleep settles (lofi.html:355).
    var busTone: Double {
        ((3800 + 5200 * energy) * (1 - 0.45 * mood.settle)).rounded()
    }

    /// The layer's Amount pushed up or down by the energy, and down as Sleep settles (lofi.html:223).
    func busy(_ layer: LofiLayer) -> Double {
        let amount = mood.amounts[layer.rawValue] ?? layer.defaultAmount
        return min(max(amount + (energy - 0.5) * 0.6 - 0.5 * mood.settle, 0), 1)
    }

    private mutating func chooseKey(using generator: inout some RandomNumberGenerator) {
        let key = [5, 2, 9, 3].randomElement(using: &generator)!  // F, D, A or Eb major (lofi.html:167)
        self.key = key
        home = Int.random(in: 0..<Self.progressions.count, using: &generator)  // lofi.html:678
        melodyScale = MusicTheory.scale(key: key, intervals: [0, 2, 4, 7, 9], in: 64...86)  // lofi.html:275-276
        amountsUsed = Dictionary(uniqueKeysWithValues: LofiLayer.allCases.map { ($0, busyAmount($0)) })
    }

    private func busyAmount(_ layer: LofiLayer) -> Double { mood.amounts[layer.rawValue] ?? layer.defaultAmount }

    /// A new Amount makes a new pattern for the layer (lofi.html:634).
    private mutating func regenerateWhenTheAmountChanged(using generator: inout some RandomNumberGenerator) {
        for layer in LofiLayer.allCases where amountsUsed[layer] != busyAmount(layer) {
            amountsUsed[layer] = busyAmount(layer)
            if layer != .melody, patterns[layer] != nil { generate(layer, using: &generator) }
        }
    }

    /// Starts a Section or moves on one bar in it, then writes the notes of the bar's steps from the window's start.
    /// Bars at and after `sectionEndBar` belong to the next Section.
    private mutating func composeBar(
        _ bar: Int, _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) {
        let inNext = bar >= context.sectionEndBar
        let section = inNext ? context.nextSection : context.section
        if sectionID == nil || (inNext ? sectionStartBar != context.sectionEndBar : sectionID != section.id) {
            sectionStartBar = inNext ? context.sectionEndBar : bar
            startSection(section, using: &generator)
        } else {
            advanceBar(
                bar - sectionStartBar, isLast: !inNext && bar == context.sectionEndBar - 1,
                upcoming: context.nextSection, using: &generator)
        }
        let clock = context.clock
        let first = bar * clock.stepsPerBar
        let stepSeconds =
            (clock.time(ofStep: first + clock.stepsPerBar) - clock.time(ofStep: first))
            / Double(clock.stepsPerBar)
        for step in 0..<clock.stepsPerBar {
            let time = clock.time(ofStep: first + step)
            guard time >= context.window.lowerBound else { continue }
            let notes = notes(atStep: step % 16, time: time, stepSeconds: stepSeconds, using: &generator)
            // A note may start a few ms before its step; it never starts before the window.
            pending += notes.map { note in
                var note = note
                note.time = max(note.time, context.window.lowerBound)
                return note
            }
        }
    }

    /// A Section starts: its chords, the parts that play, new patterns and a new motif (lofi.html:494-516).
    private mutating func startSection(_ section: Section, using generator: inout some RandomNumberGenerator) {
        let rule = LofiSectionRule(id: section.id)
        sectionID = section.id
        sectionEnergy = section.energy ?? rule.energy
        fillBar = false
        switch rule.chords {
        case .new:  // lofi.html:499
            let others = Self.progressions.indices.filter { $0 != home && $0 != progressionIndex }
            setProgression(others.randomElement(using: &generator)!)
        case .keep where !progression.isEmpty:  // lofi.html:501
            chordIndex += 1
        case .home, .keep:  // lofi.html:500
            setProgression(home)
        }
        enterChord(using: &generator)
        for layer in LofiLayer.allCases {
            var on = rule.parts.contains(layer)
            if layer == .melody, let chance = rule.melodyChance {
                on = Double.random(in: 0..<1, using: &generator) < chance
            }
            // A part sits out now and then in Relax (lofi.html:506).
            if on, mood.purpose == .relax, [.hats, .bass, .melody].contains(layer),
                Double.random(in: 0..<1, using: &generator) < 0.12
            {
                on = false
            }
            if layer == .melody, sleepStopsTheMelody { on = false }  // lofi.html:507
            if on { active.insert(layer) } else { active.remove(layer) }
            generate(layer, using: &generator)
        }
        newMotif(using: &generator)
        melodyBar(0, using: &generator)
        easeEnergy(by: 0.6)  // lofi.html:512
    }

    /// One more bar of the Section (lofi.html:517-529).
    private mutating func advanceBar(
        _ sectionBar: Int, isLast: Bool, upcoming: Section, using generator: inout some RandomNumberGenerator
    ) {
        easeEnergy(by: 0.5)
        chordIndex += 1
        enterChord(using: &generator)
        if sectionBar % 4 == 0 {
            for layer in LofiLayer.allCases { mutate(layer, using: &generator) }
        }
        generate(.vinyl, using: &generator)
        melodyBar(sectionBar, using: &generator)
        // The last bar: a snare fill in Relax when the drums play now and in the next Section (lofi.html:531-539).
        if isLast {
            let drumsNow = LofiSectionRule(id: sectionID ?? "").parts.contains(.drums) && active.contains(.drums)
            let drumsNext = LofiSectionRule(id: upcoming.id).parts.contains(.drums)
            fillBar = mood.purpose == .relax && drumsNow && drumsNext
        }
    }

    /// Whether Sleep has settled far enough that the melody stops (lofi.html:507, checked every bar).
    var sleepStopsTheMelody: Bool { mood.purpose == .sleep && mood.settle > 0.6 }

    /// Moves the energy toward the Section's, by Purpose (lofi.html:477-487). Focus keeps it inside 0.44 to 0.56
    /// even while it eases from another Purpose.
    private mutating func easeEnergy(by share: Double) {
        let target =
            switch mood.purpose {
            case .focus: min(max(0.5 + (sectionEnergy - 0.5) * 0.25, 0.44), 0.56)
            case .sleep: min(sectionEnergy, 0.5) + (0.04 - min(sectionEnergy, 0.5)) * mood.settle
            case .relax: sectionEnergy
            }
        let before = energy
        energy += (target - energy) * share
        switch mood.purpose {
        case .sleep: energy = min(energy, before)  // Sleep never climbs (lofi.html:486).
        case .focus: energy = min(max(energy, 0.44), 0.56)
        case .relax: break
        }
    }

    private mutating func setProgression(_ index: Int) {
        progressionIndex = index
        progression = Self.progressions[index].map { Chord(root: (key! + $0.degree) % 12, quality: $0.quality) }
        chordIndex = 0
    }

    private mutating func enterChord(using generator: inout some RandomNumberGenerator) {
        voicing = MusicTheory.voicing(of: chord, after: voicing, in: 50...77, using: &generator)  // lofi.html:491
    }

    var chord: Chord { progression[chordIndex % progression.count] }

    /// One chord per bar, as semitones above the key (lofi.html:169-176).
    static let progressions: [[(degree: Int, quality: ChordQuality)]] = [
        [(0, .major9), (9, .minor9), (2, .minor9), (7, .dominant13)],  // I vi ii V
        [(5, .major9), (4, .minor9), (2, .minor11), (0, .major9)],  // IV iii ii I
        [(5, .major9), (5, .minor6), (0, .sixNine), (9, .minor9)],  // IV iv I vi
        [(2, .minor9), (7, .dominant13), (0, .major9), (9, .sevenFlat9)],  // ii V I VI
        [(9, .minor9), (2, .minor11), (7, .dominant9), (0, .major9)],  // vi ii V I
        [(0, .major9), (4, .halfDiminished), (9, .sevenFlat9), (2, .minor9)],  // I iii(b5) VI ii
    ]
}
