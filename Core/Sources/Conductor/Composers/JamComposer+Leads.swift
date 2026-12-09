import Foundation

/// One step of a lead's phrase (jam.html:330-335).
struct JamLeadNote: Equatable, Sendable {
    var midi: Int
    /// In steps, from 1 to 8.
    var length: Int
    var velocity: Double
    /// The guitar bends up into the note by this many semitones, or 0.
    var bend = 0
    /// The horn falls off the end of the note.
    var fall = false
}

/// A lead's range and register in scale steps from the vamp's key; the register climbs by `rise` as a solo builds
/// (jam.html:206-208).
struct JamLeadRange: Sendable {
    var low: Int
    var high: Int
    var center: Int
    var rise: Int

    func clamp(_ position: Int) -> Int { min(max(position, low), high) }
}

extension JamLayer {
    var leadRange: JamLeadRange {
        self == .guitar
            ? JamLeadRange(low: 0, high: 14, center: 5, rise: 5) : JamLeadRange(low: -5, high: 9, center: 0, rise: 5)
    }

    /// The lead who is not this one (jam.html:205).
    var otherLead: JamLayer { self == .guitar ? .horn : .guitar }
}

extension JamChord.Quality {
    /// The chord tones above the root that a phrase lands on (jam.html:187).
    var chordTones: [Int] {
        switch self {
        case .minor: [0, 3, 7, 10, 14]
        case .dominant: [0, 4, 7, 10, 14, 21]
        }
    }
}

extension JamComposer {
    static let leads = [JamLayer.guitar, .horn]
    /// The Dorian scale (jam.html:185).
    static let dorian = [0, 2, 3, 5, 7, 9, 10]
    /// One release time constant after the note-off, guitar and horn (jam.html:497, 516).
    static let leadTail = 0.05
    /// The fall voices `horn-fall-30` to `horn-fall-85` hold this many seconds.
    static let fallHolds = [0.3, 0.55, 0.85]

    /// The scale step `index` of the Dorian scale on `key`, as a MIDI note (jam.html:186).
    static func degree(_ index: Int, key: Int) -> Int {
        key + dorian[scaleIndex(index)] + 12 * Int((Double(index) / 7).rounded(.down))
    }

    /// The nearest scale step to `index` that is a chord tone, looking 0, 1, -1, 2 and -2 steps away (jam.html:190).
    static func snap(_ index: Int, to pitchClasses: [Int]) -> Int {
        for offset in [0, 1, -1, 2, -2] where pitchClasses.contains(dorian[scaleIndex(index + offset)]) {
            return index + offset
        }
        return index
    }

    /// The step's place in the scale's octave, from 0 to 6.
    private static func scaleIndex(_ index: Int) -> Int { (index % 7 + 7) % 7 }

    /// The fall voice whose hold is nearest the note's length.
    static func fallVoice(holding seconds: Double) -> String {
        let hold = fallHolds.min { abs($0 - seconds) < abs($1 - seconds) }!
        return "horn-fall-\(Int((hold * 100).rounded()))"
    }

    /// A solo is phrases of one to three bars with rests between them; rests get rarer as it builds
    /// (jam.html:340-350).
    static func soloPlan(bars: Int, using generator: inout some RandomNumberGenerator) -> [Bool] {
        guard bars > 0 else { return [] }
        var plan: [Bool] = []
        while plan.count < bars {
            let progress = Double(plan.count) / Double(bars)
            plan += Array(repeating: true, count: 1 + Int(generator.uniform() * (progress < 0.5 ? 2 : 3)))
            if generator.uniform() < 0.8 - 0.6 * progress { plan.append(false) }
        }
        plan = Array(plan.prefix(bars))
        plan[bars - 1] = true
        if bars >= 4, !plan.contains(false) { plan[2] = false }
        return plan
    }

    /// The bar's phrases: the soloist's, the trade's turn, the hits or a short lick in a groove (jam.html:670-677).
    mutating func planLeads(progress: Double, isLast: Bool, using generator: inout some RandomNumberGenerator) {
        phrases = [:]
        switch sectionID {
        case "solo": planSolo(progress: progress, isLast: isLast, using: &generator)
        case "trade": planTrade(progress: progress, using: &generator)
        case "hits":  // jam.html:673
            for lead in Self.leads {
                let midi = chord.voicing[lead == .guitar ? 3 : 2] + 12
                phrases[lead] = (0..<16).map {
                    hitsFigure.contains($0) ? JamLeadNote(midi: midi, length: 2, velocity: 0.9) : nil
                }
            }
        case "groove" where sectionBar % 4 == 3 && !isLast:  // jam.html:674-677
            guard generator.uniform() < 0.3 * (1 - mood.settle) else { return }
            let lead = Self.leads.randomElement(using: &generator)!
            if active.contains(lead) {
                phrases[lead] = phraseBar(
                    lead, build: 0.15, from: 8, to: 15, endPhrase: true, rhythm: nil, using: &generator)
            }
        default: break
        }
    }

    /// The soloist rests and the band drops back with them, or plays a phrase that may restate its motif
    /// (jam.html:634-647). A Section longer than the plan keeps soloing.
    private mutating func planSolo(progress: Double, isLast: Bool, using generator: inout some RandomNumberGenerator) {
        let plan = soloPlan
        let plays = { (bar: Int) in bar >= plan.count || plan[bar] }
        guard plays(sectionBar) else {
            dropBack = true
            phraseEnded = true
            return
        }
        let start = sectionBar == 0 || phraseEnded
        let end = isLast || !plays(sectionBar + 1) || (!start && generator.uniform() < 0.3)
        let from = start ? [0, 0, 1, 2].randomElement(using: &generator)! : 0
        let to = end ? 10 + Int(generator.uniform() * 4) : 16
        let motif = motifs[soloist]
        let rhythm = start && motif != nil && generator.uniform() < 0.4 ? motif : nil
        let phrase = phraseBar(
            soloist, build: progress, from: from, to: to, endPhrase: end, rhythm: rhythm, using: &generator)
        phrases[soloist] = phrase
        if start { motifs[soloist] = phrase.indices.filter { phrase[$0] != nil } }
        phraseEnded = end
    }

    /// Turns of two bars; the answer picks up where the call left off and often echoes its rhythm
    /// (jam.html:648-657).
    private mutating func planTrade(progress: Double, using generator: inout some RandomNumberGenerator) {
        let turn = sectionBar / 2
        let bar = sectionBar % 2
        let answering = turn % 2 == 1
        let lead = answering ? tradeCaller.otherLead : tradeCaller
        let end = bar == 1
        if bar == 0 {
            let other = lead.otherLead
            let position = leadPosition[other, default: other.leadRange.center]
            leadPosition[lead] = lead.leadRange.clamp(position - other.leadRange.center + lead.leadRange.center)
        }
        let call = tradeCalls[bar]
        let echoes = answering && call != nil && generator.uniform() < 0.7
        let to = end ? 10 + Int(generator.uniform() * 3) : 16
        let phrase = phraseBar(
            lead, build: 0.25 + 0.55 * progress, from: 0, to: to, endPhrase: end, rhythm: echoes ? call : nil,
            using: &generator)
        phrases[lead] = phrase
        if !answering { tradeCalls[bar] = phrase.indices.filter { phrase[$0] != nil } }
    }

    /// One bar of a lead line from step `from` to `to`: a walk on the scale that lands on chord tones on the beat
    /// and at the phrase's end. `rhythm` gives onsets to reuse, for a motif or an answer, a scale step or two away
    /// (jam.html:310-338).
    private mutating func phraseBar(
        _ lead: JamLayer, build: Double, from: Int, to: Int, endPhrase: Bool, rhythm: [Int]?,
        using generator: inout some RandomNumberGenerator
    ) -> [JamLeadNote?] {
        let range = lead.leadRange
        let key = Self.vamps[vampIndex].key
        let chord = chord
        let pitchClasses = chord.quality.chordTones.map { MusicTheory.pitchClass(chord.root - key + $0) }
        let density = min(max(0.05 + amount(lead) * 0.5 + build * 0.55, 0.1), 0.95)
        var onsets = rhythm?.filter { (from..<to).contains($0) } ?? []
        if onsets.isEmpty {
            onsets = (from..<to).filter { step in
                generator.uniform() < (step % 2 == 1 ? 0.7 * density * density : 0.2 + 0.6 * density)
            }
        }
        if onsets.isEmpty { onsets = [from] }
        let center = Double(range.center) + Double(range.rise) * build
        var position = leadPosition[lead, default: range.center]
        if rhythm != nil { position = range.clamp(position + [-2, -1, 1, 2].randomElement(using: &generator)!) }
        var phrase = [JamLeadNote?](repeating: nil, count: 16)
        for (index, step) in onsets.enumerated() {
            let last = index == onsets.count - 1
            if index > 0 || rhythm == nil {
                let move =
                    generator.uniform() < 0.55 ? 1 : generator.uniform() < 0.6 ? 2 : 3 + Int(generator.uniform() * 3)
                let chance = Double(position) < center - 2 ? 0.75 : Double(position) > center + 2 ? 0.25 : 0.5
                position = range.clamp(position + (generator.uniform() < chance ? move : -move))
            }
            if step % 4 == 0 || last { position = range.clamp(Self.snap(position, to: pitchClasses)) }
            let next = last ? (endPhrase ? 16 : to) : onsets[index + 1]
            let length =
                last && endPhrase ? max(2, min(next - step, 6)) : generator.uniform() < 0.22 ? 1 : next - step
            let accent = step % 4 == 0 ? 0.08 : 0
            let lift = (Double(position) - center) * 0.02
            let velocity = 0.55 + 0.3 * build + accent + lift + Self.gauss(&generator) * 0.08
            let bend =
                lead == .guitar && length >= 2 && generator.uniform() < 0.2
                ? [1, 2].randomElement(using: &generator)! : 0
            let fall = lead == .horn && last && endPhrase && generator.uniform() < 0.35
            phrase[step] = JamLeadNote(
                midi: Self.degree(position, key: key), length: min(max(length, 1), 8),
                velocity: min(max(velocity, 0.3), 1), bend: bend, fall: fall)
        }
        leadPosition[lead] = position
        return phrase
    }

    /// A lead note held for 0.95 of its steps (jam.html:569-574). A long note has vibrato, and a bend or a fall has
    /// its own voice (jam.html:492-493, 505-507). A fall has no release: its voice holds the nearest length.
    func leadNotes(
        _ lead: JamLayer, atStep step: Int, at: Double, times: [Double],
        using generator: inout some RandomNumberGenerator
    ) -> [Note] {
        guard let note = phrases[lead]?[step] ?? nil else { return [] }
        let velocity = note.velocity * (0.8 + 0.3 * energy) * (1 - 0.3 * mood.settle) * Self.humanize(&generator)
        let held = Double(note.length) * (times[16] - times[0]) / 16 * 0.95
        var release: Double? = at + held + Self.leadTail - Self.releaseFade
        let voice: String
        if lead == .guitar {
            voice = note.bend > 0 ? "guitar-bend\(note.bend)" : held > 0.22 ? "guitar-vib" : "guitar"
        } else if note.fall {
            voice = Self.fallVoice(holding: held)
            release = nil
        } else {
            voice = held > 0.25 ? "horn-vib" : "horn"
        }
        return [
            Note(layer: lead.rawValue, voice: voice, midi: note.midi, velocity: velocity, time: at, release: release)
        ]
    }
}
