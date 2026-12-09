import Foundation

/// Turns the notes of one composed Element into plays of its Variants.
struct NoteMap {
    private let element: String
    private let variants: [(voice: String?, midi: Int?, velocity: Double?)]

    init(element: SceneElement) {
        self.element = element.id
        variants = element.sound.variants.map { ($0.voice, $0.midi, $0.velocity) }
    }

    /// Plays the Variant of the note's voice with the nearest MIDI pitch, shifted by varispeed, and of those the one
    /// rendered nearest the note's velocity. A pitch tie goes to the lower pitch. The level is the note's velocity,
    /// because each recording is divided by the velocity it was rendered at. Nil when the Element has no Variant of
    /// that voice. The note's Distance is `distance` plus its offset, from 0 to 1.
    func play(_ note: Note, distance: Double) -> EventPlay? {
        var candidates = variants.indices.filter { variants[$0].voice == note.voice }
        guard !candidates.isEmpty else { return nil }
        var rate = 1.0
        if let midi = note.midi,
            let nearest = candidates.compactMap({ variants[$0].midi }).min(by: {
                (abs($0 - midi), $0) < (abs($1 - midi), $1)
            })
        {
            candidates = candidates.filter { variants[$0].midi == nearest }
            rate = pow(2, Double(midi - nearest) / 12)
        }
        let distanceToVelocity = { (index: Int) in abs((variants[index].velocity ?? 1) - note.velocity) }
        let variant = candidates.min { distanceToVelocity($0) < distanceToVelocity($1) }!
        return EventPlay(
            element: element, variant: variant, clip: 0, time: note.time, pan: note.pan,
            distance: min(max(distance + note.distanceOffset, 0), 1),
            rate: rate, level: note.velocity, release: note.release, hold: note.hold)
    }
}
