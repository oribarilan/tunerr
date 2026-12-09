import Foundation

extension KalimbaComposer {
    /// One note of a phrase, before it has a time.
    struct PhraseNote: Equatable, Sendable {
        var midi: Int
        var beats: Double
        var velocity: Double
    }

    /// The melody and the answer that one call of `planPhrase` wrote. Both are empty when the phrase is a rest.
    struct PhrasePlan: Sendable {
        var melody: [Note] = []
        var answer: [Note] = []
        var canon = false
    }

    /// Plans the phrase that starts at `start` (354-384). A new Section starts first, with a breath of 2 beats. A low
    /// tine may sound on the phrase's start; then the phrase plays, or only rests, and the answer may follow from the
    /// other side. Each note starts up to 10 ms early or late, never before its phrase. The next phrase starts after
    /// the last note's beats and a rest.
    @discardableResult
    mutating func planPhrase(at start: Double, using generator: inout some RandomNumberGenerator) -> PhrasePlan {
        var time = start
        if startUpcomingSection(at: time, using: &generator) { time += 2 * beat(at: time) }
        let settle = mood.settle
        let beat = beat(at: time)
        let distance = 0.3 * settle
        let rest =
            MusicTheory.lerp(9, 1.5, energy) * (0.8 + 0.6 * generator.uniform()) * (1 + 1.5 * settle)
            * MusicTheory.lerp(1.3, 0.7, amount("kalimba")) * beat
        if generator.uniform() < min(0.9, rule.low * MusicTheory.lerp(0.15, 1.5, amount("low")) * (1 - 0.5 * settle)) {
            let midi = key.root - [12, 12, 5, 24].randomElement(using: &generator)!
            pending.append(
                Note(
                    layer: "low", voice: "tine", midi: midi, velocity: 0.7 * (1 - 0.3 * settle), time: time,
                    release: nil, pan: (generator.uniform() - 0.5) * 0.3, distanceOffset: distance))
        }
        var plan = PhrasePlan()
        if generator.uniform() > MusicTheory.lerp(1, rule.play, purposeScale) * (1 - 0.3 * settle) {
            nextPhraseAt = time + rest
            return plan
        }
        let phrase = nextPhrase(using: &generator)
        var offset = 0.0
        for note in phrase {
            plan.melody.append(
                tine(
                    "kalimba", note, at: time + offset, notBefore: time, settle: settle,
                    pan: melody.side * 0.4, using: &generator))
            offset += note.beats * beat
        }
        var end = time + offset
        let chance =
            amount("answer") * 1.6 * MusicTheory.lerp(1, rule.answer, purposeScale) * purposeReact * (1 - 0.8 * settle)
        if generator.uniform() < min(0.95, chance) {
            plan.canon = rule.canon && mood.purpose == .relax && generator.uniform() < 0.6
            let answer = self.answer(to: phrase, canon: plan.canon, using: &generator)
            let lastBeats = phrase.last!.beats
            let at =
                plan.canon ? time + 2 * beat : time + offset - (lastBeats - (0.75 + 0.75 * generator.uniform())) * beat
            var answerOffset = 0.0
            for note in answer {
                plan.answer.append(
                    tine(
                        "answer", note, at: at + answerOffset, notBefore: at, settle: settle,
                        pan: -melody.side * 0.6, using: &generator))
                answerOffset += note.beats * beat
            }
            end = max(end, at + answerOffset)
        }
        pending += plan.melody + plan.answer
        nextPhraseAt = end + rest
        return plan
    }

    /// A phrase: a short random walk on the scale, from the key's root up two octaves, that comes to rest on the root
    /// or the fifth for at least 2 beats. The last phrase returns with a 35% chance, shifted and with one note changed.
    /// The length grows with the energy and the Amount; the notes get shorter with the energy (318-343).
    mutating func nextPhrase(using generator: inout some RandomNumberGenerator) -> [PhraseNote] {
        let notes = key.notes(from: key.root, to: key.root + 24)
        let top = notes.count - 1
        let step = { (midi: Int, by: Int) in notes[min(max(MusicTheory.nearestIndex(of: midi, in: notes) + by, 0), top)]
        }
        var phrase: [PhraseNote]
        if let last = melody.last, generator.uniform() < 0.35 {
            let shift = [0, 0, 1, -1].randomElement(using: &generator)!
            phrase = last.map { PhraseNote(midi: step($0.midi, shift), beats: $0.beats, velocity: $0.velocity) }
            let changed = Int(generator.uniform() * Double(phrase.count))
            phrase[changed].midi = step(phrase[changed].midi, [-1, 1].randomElement(using: &generator)!)
        } else {
            let count =
                MusicTheory.lerp(1 + 2 * energy, 3 + 6 * energy, generator.uniform()) * (0.6 + 0.8 * amount("kalimba"))
            let durations: [Double] =
                energy < 0.4 ? [1, 1.5, 2, 2, 3] : energy < 0.7 ? [0.5, 1, 1, 1.5, 2] : [0.5, 0.5, 1, 1, 1.5]
            phrase = []
            for index in 0..<max(1, Int(count.rounded())) {
                if generator.uniform() < 0.3 { melody.direction = -melody.direction }
                let move =
                    generator.uniform() < 0.12
                    ? 0 : melody.direction * [1, 1, 1, 2, 2, 3].randomElement(using: &generator)!
                melody.index += move
                if !notes.indices.contains(melody.index) {
                    melody.direction = -melody.direction
                    melody.index = min(max(melody.index - 2 * move, 0), top)
                }
                let beats = durations.randomElement(using: &generator)!
                let velocity = index == 0 ? 0.85 : 0.6 + 0.2 * generator.uniform()
                phrase.append(PhraseNote(midi: notes[melody.index], beats: beats, velocity: velocity))
            }
        }
        melody.index = MusicTheory.homeIndex(
            near: MusicTheory.nearestIndex(of: phrase[phrase.count - 1].midi, in: notes), in: notes, key: key.root)
        phrase[phrase.count - 1].midi = notes[melody.index]
        phrase[phrase.count - 1].beats = max(phrase[phrase.count - 1].beats, 2)
        melody.last = phrase
        return phrase
    }

    /// The answer: the last 3 to 5 notes of the phrase an octave up, sometimes one scale step off, or for a canon the
    /// whole phrase an octave up. It is softer and also comes to rest on the root or the fifth (345-352).
    func answer(
        to phrase: [PhraseNote], canon: Bool, using generator: inout some RandomNumberGenerator
    ) -> [PhraseNote] {
        let notes = key.notes(from: key.root + 12, to: key.root + 36)
        let shift = canon ? 0 : [0, 0, 1, -1].randomElement(using: &generator)!
        let source = canon ? phrase[...] : phrase.suffix(min(phrase.count, 3 + Int(generator.uniform() * 3)))
        var answer = source.map { note in
            let index = min(max(MusicTheory.nearestIndex(of: note.midi + 12, in: notes) + shift, 0), notes.count - 1)
            return PhraseNote(midi: notes[index], beats: note.beats, velocity: note.velocity * 0.85)
        }
        let last = MusicTheory.nearestIndex(of: answer[answer.count - 1].midi, in: notes)
        answer[answer.count - 1].midi = notes[MusicTheory.homeIndex(near: last, in: notes, key: key.root)]
        return answer
    }

    /// One tine of the melody or the answer: up to 10 ms early or late but never before its phrase, softer as Sleep
    /// settles, panned to its side with a little spread, and farther by 0.3 × the settle (365, 376).
    private func tine(
        _ layer: String, _ note: PhraseNote, at time: Double, notBefore start: Double, settle: Double, pan: Double,
        using generator: inout some RandomNumberGenerator
    ) -> Note {
        let time = max(time + (generator.uniform() - 0.5) * 0.02, start)
        return Note(
            layer: layer, voice: "tine", midi: note.midi, velocity: note.velocity * (1 - 0.4 * settle), time: time,
            release: nil, pan: pan + (generator.uniform() - 0.5) * 0.15, distanceOffset: 0.3 * settle)
    }
}
