import Foundation

/// Composes Lounge as `prototypes/music/lounge.html` does: a bossa nova of brushes, a rim clave, nylon guitar, upright
/// bass and vibes phrases in a random key, two chords to a cycle of 16 eighth-note steps. One clock bar is the
/// prototype's cycle (lounge.html:228). Each rule cites the prototype line it follows. The vibes tremolo belongs to the
/// Scene file, and the engine's level movement stands in for the prototype's level wander (lounge.html:588-590).
public struct LoungeComposer: Composer {
    /// The key as a pitch class, chosen on the first window. Remix keeps it.
    private(set) var key: Int?
    /// The patterns of every layer. The vibes pattern is a new phrase each cycle.
    var patterns: [LoungeLayer: [LoungeHit?]] = [:]
    /// From 0 to 1. It eases toward the Section's energy and pushes each layer's Amount up or down (lounge.html:221).
    private(set) var energy = 0.25

    var mood = Mood()
    var active: Set<LoungeLayer> = []
    var rule = LoungeSectionRule(id: "")
    var fill: LoungeFill?
    /// The two chords of the cycle, one per 4/4 bar.
    var half: [VoicedChord] = []
    /// The next cycle's first chord, voiced early so that the guitar can anticipate it (lounge.html:327).
    var ahead: VoicedChord?
    var phraseLeft = 0
    var restLeft = 1
    var vibesLast = 74
    private var home = 0
    private var progression: ProgressionID?
    private var position = 0
    private var lastVoicing: [Int]?
    private var queued: QueuedSection?
    private var sectionID: String?
    private var sectionStartBar = 0
    private var sectionEnergy = 0.5
    private var nextBar = 0
    private var pending: [Note] = []
    private var amountsUsed: [LoungeLayer: Double] = [:]

    public init() {}

    /// What the conductor tells the composer each window that the patterns depend on.
    struct Mood {
        var purpose = Purpose.relax
        var settle = 0.0
        var amounts: [String: Double] = [:]
    }

    /// A chord with the guitar's notes for it.
    struct VoicedChord: Equatable, Sendable {
        var chord: Chord
        var notes: [Int]
    }

    /// One progression: the set it comes from and its place in the set.
    struct ProgressionID: Equatable, Sendable {
        var set: LoungeSectionRule.Progressions
        var index: Int
    }

    /// The next Section's progression and first chord, picked on the last cycle (lounge.html:563-566).
    private struct QueuedSection: Sendable {
        var id: String
        var progression: ProgressionID
        var first: VoicedChord
    }

    public mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        mood = Mood(purpose: context.purpose, settle: context.settle, amounts: context.amounts)
        if key == nil { chooseKey(using: &generator) }
        regenerateWhenTheAmountChanged(using: &generator)
        let clock = context.clock
        let window = context.window
        // Each cycle is composed when the window first reaches it; its notes wait until their window comes.
        nextBar = max(nextBar, clock.step(atOrAfter: window.lowerBound) / clock.stepsPerBar)
        while nextBar <= clock.bar + 1, clock.time(ofStep: nextBar * clock.stepsPerBar) < window.upperBound {
            composeBar(nextBar, context, using: &generator)
            nextBar += 1
        }
        // After a clock jump, the notes before the window are in the past.
        pending.removeAll { $0.time < window.lowerBound }
        let notes = pending.filter { $0.time < window.upperBound }.sorted { $0.time < $1.time }
        pending.removeAll { $0.time < window.upperBound }
        return ComposerOutput(notes: notes, busTone: Self.busTone)
    }

    /// Sleep walks verse, calm and hush by thirds of the settle and never walks back up (lounge.html:506). Relax and
    /// Focus leave the pick to the conductor, whose candidates already follow the Purpose (lounge.html:507-508).
    public func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        guard purpose == .sleep else { return nil }
        let path = ["verse", "calm", "hush"]
        let here = path.firstIndex(of: section) ?? -1
        return path[max(here, min(2, Int(settle * 3)))]
    }

    /// New patterns in the same key: the prototype picks its key and its home progression once, when the page loads
    /// (lounge.html:167, 222). The conductor's Remix also starts a different Section, and that start makes new
    /// patterns again and picks the Section's progression.
    public mutating func remix(using generator: inout some RandomNumberGenerator) {
        for layer in LoungeLayer.allCases { generate(layer, using: &generator) }
    }

    /// The warm low-pass on the bus stays put (lounge.html:346).
    static let busTone = 11000.0

    /// The layer's Amount pushed up or down by the energy, and down as Sleep settles (lounge.html:225).
    func busy(_ layer: LoungeLayer) -> Double {
        min(max(amount(layer) + (energy - 0.5) * 0.6 - 0.5 * mood.settle, 0), 1)
    }

    private func amount(_ layer: LoungeLayer) -> Double { mood.amounts[layer.rawValue] ?? layer.defaultAmount }

    private mutating func chooseKey(using generator: inout some RandomNumberGenerator) {
        key = [0, 5, 10, 3, 7].randomElement(using: &generator)!  // C, F, Bb, Eb or G major (lounge.html:167)
        home = Int.random(in: 0..<Self.progressions[.home]!.count, using: &generator)  // lounge.html:222
        amountsUsed = Dictionary(uniqueKeysWithValues: LoungeLayer.allCases.map { ($0, amount($0)) })
    }

    /// A new Amount makes a new pattern for that layer only (lounge.html:656).
    private mutating func regenerateWhenTheAmountChanged(using generator: inout some RandomNumberGenerator) {
        for layer in LoungeLayer.allCases where amountsUsed[layer] != amount(layer) {
            amountsUsed[layer] = amount(layer)
            if patterns[layer] != nil { generate(layer, using: &generator) }
        }
    }

    /// Starts a Section or moves on one cycle in it, then writes the notes of the cycle's steps from the window's
    /// start. Bars at and after `sectionEndBar` belong to the next Section.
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

    /// A Section starts: its progression, the parts that play, new patterns and the first cycle (lounge.html:521-543).
    private mutating func startSection(_ section: Section, using generator: inout some RandomNumberGenerator) {
        let fresh = section.id != sectionID || progression == nil
        let queued = self.queued?.id == section.id ? self.queued : nil
        self.queued = nil
        rule = LoungeSectionRule(id: section.id)
        sectionID = section.id
        sectionEnergy = section.energy ?? rule.energy
        fill = nil
        if fresh { progression = queued?.progression ?? pickProgression(for: rule, using: &generator) }
        for layer in LoungeLayer.allCases {
            var on = rule.parts.contains(layer)
            // The rim or the vibes sit out now and then in Relax, outside the solo (lounge.html:530).
            if on, mood.purpose == .relax, [.rim, .vibes].contains(layer), !rule.solo,
                generator.uniform() < 0.12
            {
                on = false
            }
            if mood.purpose == .sleep, layer.isDrum, mood.settle > 0.5 { on = false }  // lounge.html:531
            if on { active.insert(layer) } else { active.remove(layer) }
            generate(layer, using: &generator)
        }
        easeEnergy(by: 0.6)  // lounge.html:535
        enterCycle(fresh: fresh, first: queued?.first, using: &generator)
        if fresh {  // lounge.html:537
            phraseLeft = 0
            restLeft = rule.solo ? 0 : 1
        }
        vibesCycle(using: &generator)
    }

    /// One more cycle of the Section (lounge.html:550-556).
    private mutating func advanceBar(
        _ sectionBar: Int, isLast: Bool, upcoming: Section, using generator: inout some RandomNumberGenerator
    ) {
        fill = nil
        easeEnergy(by: 0.5)
        enterCycle(fresh: false, first: nil, using: &generator)
        if sectionBar % 2 == 0 {
            for layer in LoungeLayer.allCases { mutate(layer, using: &generator) }
        }
        vibesCycle(using: &generator)
        if isLast { transition(to: upcoming, using: &generator) }
    }

    /// The last cycle of a Section. The next Section's first chord is voiced now, so that the guitar can anticipate
    /// it (lounge.html:563-567). Relax gets a fill: the drums stop, the brushes count the band in, or a brush roll
    /// leads into a new Section with drums (lounge.html:568-573).
    private mutating func transition(to upcoming: Section, using generator: inout some RandomNumberGenerator) {
        if upcoming.id != sectionID {
            let next = pickProgression(for: LoungeSectionRule(id: upcoming.id), using: &generator)
            let chord = makeChord(0, of: next, using: &generator)
            let first = VoicedChord(chord: chord, notes: voicing(chord, after: half[1].notes, using: &generator))
            queued = QueuedSection(id: upcoming.id, progression: next, first: first)
            ahead = first
        }
        guard mood.purpose == .relax else { return }
        let drumsNow = rule.parts.contains(.brushes) && active.contains(.brushes)
        let drumsNext = LoungeSectionRule(id: upcoming.id).parts.contains(.brushes)
        if drumsNow && !drumsNext {
            fill = .stop
        } else if !drumsNow && drumsNext {
            fill = .count
        } else if drumsNow && upcoming.id != sectionID {
            fill = .roll
        }
    }

    /// Moves the energy toward the Section's, by Purpose (lounge.html:510-520). Focus keeps it inside 0.44 to 0.56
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
        case .sleep: energy = min(energy, before)  // Sleep never climbs (lounge.html:519).
        case .focus: energy = min(max(energy, 0.44), 0.56)
        case .relax: break
        }
    }

    /// The home Section plays the home progression; the others pick one of their set that is not playing now
    /// (lounge.html:544-547).
    private func pickProgression(
        for rule: LoungeSectionRule, using generator: inout some RandomNumberGenerator
    ) -> ProgressionID {
        let set = rule.progressions
        let choices =
            set == .home
            ? [ProgressionID(set: .home, index: home)]
            : Self.progressions[set]!.indices.map { ProgressionID(set: set, index: $0) }
        guard choices.count > 1 else { return choices[0] }
        return choices.filter { $0 != progression }.randomElement(using: &generator)!
    }

    /// Two chords per cycle, each voiced by the least movement from the last (lounge.html:324-327).
    private mutating func enterCycle(
        fresh: Bool, first: VoicedChord?, using generator: inout some RandomNumberGenerator
    ) {
        if fresh { position = 0 } else { position += 2 }
        let opening: VoicedChord
        if let prepared = fresh ? first : ahead {
            opening = play(prepared)
        } else {
            opening = voiced(makeChord(position, using: &generator), using: &generator)
        }
        half = [opening, voiced(makeChord(position + 1, using: &generator), using: &generator)]
        let next = makeChord(position + 2, using: &generator)
        ahead = VoicedChord(chord: next, notes: voicing(next, after: lastVoicing, using: &generator))
    }

    /// The chord at `index` of the progression. A dominant marked for it becomes its tritone substitute at 0.1 in
    /// Focus, 0.5 in a solo and 0.3 otherwise (lounge.html:317-322).
    private func makeChord(
        _ index: Int, of id: ProgressionID? = nil, using generator: inout some RandomNumberGenerator
    ) -> Chord {
        let id = id ?? progression!
        let chords = Self.progressions[id.set]![id.index]
        let (degree, quality, substitutable) = chords[index % chords.count]
        let root = (key! + degree) % 12
        let chance = mood.purpose == .focus ? 0.1 : rule.solo ? 0.5 : 0.3
        if substitutable, generator.uniform() < chance { return Chord(root: (root + 6) % 12, quality: .sevenSharp11) }
        return Chord(root: root, quality: quality)
    }

    private mutating func voiced(_ chord: Chord, using generator: inout some RandomNumberGenerator) -> VoicedChord {
        play(VoicedChord(chord: chord, notes: voicing(chord, after: lastVoicing, using: &generator)))
    }

    /// The chord is the one that the guitar plays now: the next voicing moves from it (lounge.html:323).
    private mutating func play(_ chord: VoicedChord) -> VoicedChord {
        lastVoicing = chord.notes
        return chord
    }

    /// The guitar's voicing in 52...74 (lounge.html:182).
    private func voicing(
        _ chord: Chord, after previous: [Int]?, using generator: inout some RandomNumberGenerator
    ) -> [Int] {
        MusicTheory.voicing(of: chord, after: previous, in: 52...74, using: &generator)
    }

    /// One chord per 4/4 bar, as (semitones above the key, quality, whether a tritone substitute may replace it)
    /// (lounge.html:170-178).
    static let progressions: [LoungeSectionRule.Progressions: [[(Int, ChordQuality, Bool)]]] = [
        .intro: [[(0, .major9, false), (0, .major9, false), (2, .minor9, false), (7, .dominant13, true)]],
        .home: [
            [
                (0, .major9, false), (0, .major9, false), (9, .minor9, false), (9, .minor9, false),
                (2, .minor9, false), (2, .minor9, false), (7, .dominant13, true), (7, .sevenFlat9, true),
            ],  // I vi ii V
            [
                (0, .major9, false), (0, .major9, false), (2, .dominant9, false), (2, .dominant9, false),
                (2, .minor9, false), (1, .sevenSharp11, false), (0, .major9, false), (7, .dominant13, true),
            ],  // I II7 ii bII7 I V
        ],
        .bridge: [
            [
                (5, .major9, false), (5, .major9, false), (10, .dominant9, false), (10, .dominant9, false),
                (4, .minor9, false), (9, .sevenFlat9, false), (2, .minor9, false), (7, .dominant13, true),
            ],  // IV bVII iii VI ii V
            [
                (5, .minor9, false), (10, .dominant13, false), (0, .major9, false), (9, .minor9, false),
                (3, .major9, false), (8, .dominant13, false), (2, .minor9, false), (7, .sevenFlat9, true),
            ],  // iv bVII I vi bIII bVI ii V
        ],
        .solo: [
            [(0, .major9, false), (9, .sevenFlat9, false), (2, .minor9, false), (7, .dominant13, true)],
            [(4, .minor9, false), (9, .sevenFlat9, false), (2, .minor9, false), (7, .dominant13, true)],
        ],
        .calm: [
            [(0, .major9, false), (0, .major9, false), (5, .major9, false), (5, .minor6, false)],
            [(0, .sixNine, false), (0, .sixNine, false), (2, .minor9, false), (1, .sevenSharp11, false)],
        ],
    ]
}
