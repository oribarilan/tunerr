import Foundation

/// Composes Jam as `prototypes/music/jam.html` does: a funk band of drums, bass, clav and keys on vamps of one or two
/// chords, on 16 sixteenth-note steps to the bar, each player with its own feel. Each rule cites the prototype line
/// it follows. The keys tremolo's LFO is the Scene file's tremolo and its base gain of 0.82 is in the keys recordings
/// (jam.html:386). The engine's level movement stands in for the prototype's level wander (jam.html:721). The tempo
/// stays steady: the prototype's drift (jam.html:240, 629-631) is left out.
public struct JamComposer: Composer {
    /// The vamp that plays, an index into `vamps`. The prototype starts on the first (jam.html:228).
    private(set) var vampIndex = 0
    /// The pattern of each player in the rhythm section.
    var patterns: [JamLayer: [JamHit?]] = [:]
    /// From 0 to 1. It eases toward the Section's energy and pushes each layer's Amount up or down (jam.html:228).
    private(set) var energy = 0.45

    var mood = Mood()
    var active: Set<JamLayer> = []
    var sectionID: String?
    var sectionBar = 0
    /// How far a building Section pushes the drums, from 0 to 1 (jam.html:661).
    var heat = 0.0
    /// A crash on the bar's first step.
    var crash = false
    var fill: JamFill?
    /// The bar's bass notes, with their pitches and lengths.
    var bassLine: [JamHit?] = []
    /// How far each player pushes ahead (-) or lays back (+) this bar, in seconds (jam.html:632).
    var push: [JamLayer: Double] = [:]
    /// The steps of the stabs in the hits Section (jam.html:611).
    var hitsFigure = JamComposer.figures[0]
    private var build = 0.0
    private var sectionLength = 16
    private var sectionStartBar = 0
    private var sectionEnergy = 0.5
    private var queuedVamp: QueuedVamp?
    private var nextBar = 0
    private var pending: [Note] = []
    private var amountsUsed: [JamLayer: Double] = [:]
    /// The layers whose Amount changed: each gets a new pattern on the next bar line.
    private var retuned: Set<JamLayer> = []
    /// Each lead's phrase in the bar (jam.html:670).
    var phrases: [JamLayer: [JamLeadNote?]] = [:]
    /// Each lead's place on the scale, in scale steps from the vamp's key (jam.html:208).
    var leadPosition: [JamLayer: Int] = [
        .guitar: JamLayer.guitar.leadRange.center, .horn: JamLayer.horn.leadRange.center,
    ]
    /// The onsets with which each lead last started a solo phrase (jam.html:643).
    var motifs: [JamLayer: [Int]] = [:]
    /// The lead who solos in a solo Section (jam.html:229, 609).
    var soloist = JamLayer.horn
    /// Which bars of the solo the soloist plays; the others are rests (jam.html:609).
    var soloPlan: [Bool] = []
    /// The soloist's phrase ended on the bar before (jam.html:641-644).
    var phraseEnded = false
    /// The lead who calls first in a trade (jam.html:610).
    var tradeCaller = JamLayer.guitar
    /// The onsets of the call in each bar of a turn, which the answer may echo (jam.html:652-654).
    var tradeCalls: [Int: [Int]] = [:]
    /// The band drops back while the soloist rests (jam.html:636-637).
    var dropBack = false

    public init() {}

    /// What the conductor tells the composer each window that the patterns depend on.
    struct Mood {
        var purpose = Purpose.relax
        var settle = 0.0
        var amounts: [String: Double] = [:]
    }

    /// A new vamp for the Section that follows, picked on the last bar (jam.html:678-679).
    private struct QueuedVamp: Sendable {
        var section: String
        var vamp: Int
    }

    public mutating func compose(
        _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) -> ComposerOutput {
        mood = Mood(purpose: context.purpose, settle: context.settle, amounts: context.amounts)
        noteAmountChanges()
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
        return ComposerOutput(notes: notes, busTone: nil)
    }

    /// Sleep goes to simmer after the first Section and stays there, a simpler path than jam.html:582's. Relax and
    /// Focus leave the pick to the conductor, whose candidates already follow the Purpose (jam.html:583-585).
    public func nextSection(after section: String, candidates: [String], purpose: Purpose, settle: Double) -> String? {
        purpose == .sleep ? "simmer" : nil
    }

    /// New patterns on the same vamp, from the next bar line, with the Amounts of that bar. Remix cancels a vamp
    /// change that a Section's last bar queued. The leads forget their motifs and the trade's calls.
    public mutating func remix(using generator: inout some RandomNumberGenerator) {
        queuedVamp = nil
        retuned.formUnion(JamLayer.allCases.filter { !$0.isLead })
        motifs = [:]
        tradeCalls = [:]
    }

    /// The layer's Amount, or the prototype's busy when the Element has none.
    func amount(_ layer: JamLayer) -> Double { mood.amounts[layer.rawValue] ?? layer.defaultAmount }

    /// A new Amount gives that layer a new pattern (jam.html:807), on the next bar line.
    private mutating func noteAmountChanges() {
        for layer in JamLayer.allCases where amountsUsed[layer] != amount(layer) {
            if amountsUsed[layer] != nil { retuned.insert(layer) }
            amountsUsed[layer] = amount(layer)
        }
    }

    /// Starts a Section or moves on one bar in it, plans the bar, then writes the notes of its steps from the
    /// window's start. Bars at and after `sectionEndBar` belong to the next Section.
    private mutating func composeBar(
        _ bar: Int, _ context: ComposerContext, using generator: inout some RandomNumberGenerator
    ) {
        let inNext = bar >= context.sectionEndBar
        let section = inNext ? context.nextSection : context.section
        let fresh = sectionID == nil || (inNext ? sectionStartBar != context.sectionEndBar : sectionID != section.id)
        if fresh {
            sectionStartBar = inNext ? context.sectionEndBar : bar
            startSection(section, using: &generator)
        } else {
            crash = false
            for layer in JamLayer.allCases where retuned.contains(layer) { generate(layer, using: &generator) }
            if context.sectionEndBar != Int.max { sectionLength = context.sectionEndBar - sectionStartBar }
        }
        retuned = []
        sectionBar = bar - sectionStartBar
        planBar(
            fresh: fresh, isLast: !inNext && bar == context.sectionEndBar - 1, upcoming: context.nextSection,
            using: &generator)
        let clock = context.clock
        precondition(clock.stepsPerBar == 16, "Jam needs a bar of 16 steps")
        let first = bar * clock.stepsPerBar
        let times = (0...16).map { clock.time(ofStep: first + $0) }
        for step in 0..<16 where times[step] >= context.window.lowerBound {
            // A note may start a few ms before its step; it never starts before its bar's line or the window.
            pending += notes(atStep: step, times: times, using: &generator).map { note in
                var note = note
                note.time = max(note.time, times[0], context.window.lowerBound)
                return note
            }
        }
    }

    /// A Section starts: a queued vamp, the soloist or the trade's caller, the players who play and new patterns
    /// (jam.html:603-620).
    private mutating func startSection(_ section: Section, using generator: inout some RandomNumberGenerator) {
        let first = sectionID == nil
        if let queued = queuedVamp, queued.section == section.id { vampIndex = queued.vamp }
        queuedVamp = nil
        let rule = JamSectionRule(id: section.id)
        sectionID = section.id
        sectionEnergy = section.energy ?? rule.energy
        build = rule.build
        sectionLength = section.bars ?? rule.bars
        if section.id == "solo" {  // jam.html:609
            soloist = Self.leads.randomElement(using: &generator)!
            soloPlan = Self.soloPlan(bars: sectionLength, using: &generator)
            phraseEnded = false
        }
        if section.id == "trade" {  // jam.html:610
            tradeCaller = Self.leads.randomElement(using: &generator)!
            tradeCalls = [:]
        }
        if section.id == "hits" { hitsFigure = Self.figures.randomElement(using: &generator)! }  // jam.html:611
        for layer in JamLayer.allCases {
            var on = rule.parts.contains(layer)
            if section.id == "solo", layer.isLead { on = layer == soloist }  // jam.html:614
            // The clav or the keys sit out of a groove now and then (jam.html:615).
            if on, section.id == "groove", layer == .clav || layer == .keys, generator.uniform() < 0.12 { on = false }
            if on { active.insert(layer) } else { active.remove(layer) }
            generate(layer, using: &generator)
        }
        crash = !first && section.id != "breakdown" && section.id != "simmer"  // jam.html:619
    }

    /// One bar: the energy, each player's push, the mutations, the leads' phrases, the next vamp, a fill and the
    /// bass walk (jam.html:658-692).
    private mutating func planBar(
        fresh: Bool, isLast: Bool, upcoming: Section, using generator: inout some RandomNumberGenerator
    ) {
        let progress = sectionLength > 1 ? Double(sectionBar) / Double(sectionLength - 1) : 1
        dropBack = false
        heat = sectionID == "solo" ? progress : sectionID == "trade" ? 0.5 * progress : 0  // jam.html:661
        easeEnergy(progress)
        for layer in JamLayer.allCases {  // jam.html:632
            let swing = Self.gauss(&generator) * 0.004 * (layer == .drums ? 0.3 : 1)
            push[layer] = min(max(push[layer, default: 0] * 0.7 + swing, -0.01), 0.01)
        }
        // The parts keep shifting a little; the drums get busier through a solo (jam.html:665-669).
        if !fresh, sectionID != "hits" {
            if sectionBar % 2 == 0 { for layer in [JamLayer.drums, .bass, .clav] { mutate(layer, using: &generator) } }
            if sectionID == "solo" { mutate(.drums, using: &generator) }
            if sectionBar % 4 == 0 { mutate(.keys, using: &generator) }
        }
        planLeads(progress: progress, isLast: isLast, using: &generator)
        if isLast {  // jam.html:678-679
            queuedVamp = nil
            if generator.uniform() < Self.vampChance[upcoming.id, default: 0] {
                queuedVamp = QueuedVamp(section: upcoming.id, vamp: newVamp(using: &generator))
            }
        }
        planFill(isLast: isLast, using: &generator)
        // A chromatic walk into the next Section's root, by step (jam.html:686-690).
        var walk: [Int: Int] = [:]
        if isLast, sectionID != "hits", generator.uniform() < 0.55 * (1 - mood.settle) {
            let root = Self.vamps[queuedVamp?.vamp ?? vampIndex].chords[0].root
            let direction = root >= 31 ? -1 : 1
            walk = [13: root + 3 * direction, 14: root + 2 * direction, 15: root + direction]
        }
        planBassLine(walk: walk, using: &generator)
    }

    /// Fills at the ends of phrases and Sections, and a bigger one into a new Section (jam.html:680-685).
    private mutating func planFill(isLast: Bool, using generator: inout some RandomNumberGenerator) {
        fill = nil
        guard sectionID != "hits" || isLast else { return }
        let chance = isLast ? 0.9 : sectionBar % 4 == 3 ? 0.35 + 0.45 * energy : 0.05 * energy
        guard generator.uniform() < chance * (1 - 0.9 * mood.settle) else { return }
        let start = isLast ? (energy > 0.55 ? 8 : 12) : [12, 12, 14].randomElement(using: &generator)!
        fill = makeFill(from: start, using: &generator)
    }

    /// Moves the energy halfway toward the Section's plus its build so far, by Purpose: Focus keeps a narrow band
    /// and Sleep winds down and never climbs (jam.html:622-628, 662-663).
    private mutating func easeEnergy(_ progress: Double) {
        var target = sectionEnergy + build * progress
        switch mood.purpose {
        case .focus: target = 0.52 + (target - 0.52) * 0.3
        case .sleep: target = min(target + (0.12 - target) * mood.settle, energy)
        case .relax: break
        }
        energy += (target - energy) * 0.5
        if mood.purpose == .focus { energy = min(max(energy, 0.45), 0.6) }
    }

    /// Any vamp but the one that plays (jam.html:587).
    private func newVamp(using generator: inout some RandomNumberGenerator) -> Int {
        var index: Int
        repeat { index = Int(generator.uniform() * Double(Self.vamps.count)) } while index == vampIndex
        return index
    }

    /// The chord of the bar: the vamp's chords alternate every `bars` bars (jam.html:243).
    var chord: JamChord { chord(atSectionBar: sectionBar) }

    /// The next bar's chord, which is the first of the next Section's vamp on the last bar (jam.html:244-247).
    var nextChord: JamChord {
        if sectionBar + 1 < sectionLength { return chord(atSectionBar: sectionBar + 1) }
        return Self.vamps[queuedVamp?.vamp ?? vampIndex].chords[0]
    }

    private func chord(atSectionBar bar: Int) -> JamChord {
        let vamp = Self.vamps[vampIndex]
        return vamp.chords[bar / vamp.bars % vamp.chords.count]
    }

    /// A number from -1 to 1, most often near 0 (jam.html:163).
    static func gauss(_ generator: inout some RandomNumberGenerator) -> Double {
        (generator.uniform() + generator.uniform() + generator.uniform() - 1.5) / 1.5
    }

    /// The vamps: rootless voicings in the middle register over a bass root, alternating every `bars` bars
    /// (jam.html:169-184).
    static let vamps: [JamVamp] = [
        JamVamp(
            key: 64, bars: 2,
            chords: [
                JamChord(root: 28, quality: .minor, voicing: [55, 59, 62, 66]),  // Em9
                JamChord(root: 33, quality: .dominant, voicing: [55, 61, 66, 71]),  // A13
            ]),
        JamVamp(
            key: 62, bars: 2,
            chords: [
                JamChord(root: 38, quality: .minor, voicing: [53, 57, 60, 64]),  // Dm9
                JamChord(root: 31, quality: .dominant, voicing: [53, 59, 64, 69]),  // G13
            ]),
        JamVamp(
            key: 69, bars: 1,
            chords: [
                JamChord(root: 33, quality: .minor, voicing: [55, 60, 64, 71]),  // Am9
                JamChord(root: 38, quality: .dominant, voicing: [54, 60, 64, 69]),  // D9
            ]),
        JamVamp(
            key: 60, bars: 2,
            chords: [
                JamChord(root: 36, quality: .minor, voicing: [51, 55, 58, 62]),  // Cm9
                JamChord(root: 29, quality: .dominant, voicing: [51, 57, 62, 67]),  // F13
            ]),
        JamVamp(key: 67, bars: 4, chords: [JamChord(root: 31, quality: .minor, voicing: [53, 58, 62, 69])]),  // Gm9
    ]

    /// The chance of a new vamp at the start of each Section (jam.html:223).
    static let vampChance = ["groove": 0.45, "simmer": 0.3, "solo": 0.2]

    /// The stab figures of the hits Section, as steps (jam.html:224).
    static let figures = [[0, 3, 6], [0, 3, 6, 10], [0, 6, 10, 12], [0, 3, 8, 11, 14], [0, 7, 10]]
}

/// One or two chords that alternate every `bars` bars. Leads solo on the Dorian scale of `key` (jam.html:166-168).
struct JamVamp: Sendable {
    var key: Int
    var bars: Int
    var chords: [JamChord]
}

/// A vamp chord: the bass root, the quality and the voicing of the clav and the keys (jam.html:169-184).
struct JamChord: Equatable, Sendable {
    enum Quality: Sendable {
        case minor, dominant

        /// Root, octave, fifth, seventh, third, sixth and low seventh above the root (jam.html:188).
        var bassTones: [Int] {
            switch self {
            case .minor: [0, 12, 7, 10, 3, 5, -2]
            case .dominant: [0, 12, 7, 10, 4, 9, -2]
            }
        }
    }

    var root: Int
    var quality: Quality
    var voicing: [Int]
}

/// What a Section does: its energy, how much it climbs from its first bar to its last, its bars and the players
/// who play (jam.html:215-222).
struct JamSectionRule: Sendable {
    var energy: Double
    var build = 0.0
    var bars: Int
    var parts: Set<JamLayer>

    /// The rule of the Section with this id; an unknown id gets the groove's.
    init(id: String) {
        let all = Set(JamLayer.allCases)
        switch id {
        case "solo": (energy, build, bars, parts) = (0.52, 0.38, 16, all)
        case "trade": (energy, build, bars, parts) = (0.62, 0.18, 16, all)
        case "breakdown": (energy, bars, parts) = (0.32, 8, [.drums, .bass])
        case "hits": (energy, bars, parts) = (0.82, 4, all)
        case "simmer": (energy, bars, parts) = (0.28, 16, [.drums, .bass, .keys])
        default: (energy, bars, parts) = (0.5, 16, all)
        }
    }
}
