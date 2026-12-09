import Testing

@testable import Conductor

/// A keys Element with a soft and a hard recording at MIDI 60 and 64, as the rendered Lofi keys have.
private let keys = SceneElement(
    id: "keys", name: "Keys",
    sound: Sound(
        variants: [(60, 0.5), (60, 0.85), (64, 0.5), (64, 0.85)].map { (midi: Int, velocity: Double) in
            Variant(
                source: "keys-\(midi)-\(velocity)", clips: [Clip(file: "k.caf", duration: 2)], midi: midi,
                voice: "keys", velocity: velocity)
        }),
    timing: .composed,
    controls: Controls(volume: Control(label: "Volume", initial: 0.7)))

private func keysNote(midi: Int, velocity: Double) -> Note {
    Note(layer: "keys", voice: "keys", midi: midi, velocity: velocity, time: 1, release: nil)
}

@Test(arguments: [(61, 0.3, 0), (61, 0.7, 1), (63, 0.6, 2), (63, 1.0, 3)])
func aNotePlaysTheNearestPitchThenTheNearestVelocity(midi: Int, velocity: Double, variant: Int) throws {
    let play = try #require(NoteMap(element: keys).play(keysNote(midi: midi, velocity: velocity), distance: 0))
    #expect(play.variant == variant)
}

/// The render tool divides each recording by the velocity it was rendered at, so a recording at unity gain is the
/// prototype's note at velocity 1, and the note's velocity is its level.
@Test func theLevelIsTheNotesVelocityBecauseEachRecordingIsDividedByItsOwnVelocity() throws {
    let play = try #require(NoteMap(element: keys).play(keysNote(midi: 60, velocity: 0.8), distance: 0))
    #expect(play.variant == 1)
    #expect(play.level == 0.8)
}
