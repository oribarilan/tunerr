# Proposal

## Why

The owner approved six music scenes from the browser prototypes: Techno, Lofi, Lounge, Jam, Drift and Kalimba (`prototypes/music/`, `prototypes/techno/`, listed in `backlog.md`). On 2026-12-02 the owner asked to start work on them. They come after version 1 and do not hold up its release.

The engine plays recorded beds and events at loose times. Music needs notes that land on a beat, so the engine needs a musical clock and a composed Timing mode, in which a composer decides the time of each note. The scene model left room for a new Timing (`Core/Sources/Conductor/SceneElement.swift`).

On 2026-12-02 the owner chose how the sound gets into the app: render each prototype's instrument sounds to short audio files and play them on a beat clock, with a filter and a level per layer. The other option, porting the synthesizers to Swift, was not chosen.

## What Changes

- Add a musical clock to the conductor: tempo, steps per bar, swing, and bar and step counts, with tempo changes on bar lines.
- Add a composed Timing mode for Elements. The composer decides the time of each note, on a grid of steps (Lofi) or in beats for phrases that do not sit on a grid (Kalimba, Drift).
- Add one composer per music scene in Swift. A composer turns the clock, the Section, the energy and the Purpose into notes ahead of time, as the prototype's script does.
- Add render-time features that music needs: a release at a set time for a ringing note, a level wobble per layer (tremolo), a level dip per layer that a kick starts (Techno), a delay send, a low-pass per layer that can move, and more voices for layers that play chords.
- Add a tool that renders each prototype's voices to audio files with the prototype's own code, outside the app.
- Add the six scenes with their files, Sections, Purpose rules, fit, Home and player art, and the kind Music in the scene finder on the iPhone and the Mac.

Out of scope for this change:

- Live synthesis in the app.
- New instruments or scenes beyond the six approved prototypes.
- User-made patterns, MIDI, and tempo sync with other apps.
- The prototypes' test controls (Fast-forward, Next section) as shipped controls. The existing test panel keeps its own.
- A release date. The owner decides when music ships.
