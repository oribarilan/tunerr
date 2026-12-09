# Design

## Context

The repo has no app code. The behavior to build is in the two web prototypes in `prototypes/` (reference only) and in this change's specs. The Mac has Xcode 27.2 and XcodeGen. The app has no dependencies outside the iOS SDK.

## Goals / Non-Goals

**Goals:**

- Keep all scene logic (Timing, Sections, Dials, Reactions, Purpose) testable without audio hardware and with a fixed random seed.
- Keep the audio side small and built only from standard AVAudioEngine nodes.
- Run the engine tests on the Mac with `swift test`, without a simulator.

**Non-Goals:**

- A Scene editor. Scenes are JSON files that a developer writes.
- Custom DSP on the audio render thread.
- Grid Timing and a Clock. The types leave room for them, but this change does not build them.

## Decisions

### 1. Two parts: a conductor and a renderer

The conductor is pure Swift. It holds the Scene, the user's Control values, the Purpose, the Dials, the Section and the Reaction state. It advances in fixed ticks (100 ms) against a clock it gets from outside, and it outputs commands: "play variant 2 of the birds at time t with pan p, distance d, rate r", "set the wind level to x", "crossfade the stream to variant B". The renderer turns those commands into AVAudioEngine calls.

Alternative: one object that does both, as in the prototypes. Rejected, because then every behavior test needs real audio.

### 2. Package layout

- `TunerrEngine`: a local Swift package with three targets, `Conductor` (no AVFoundation import), `Renderer` (AVFoundation) and `Player` (the player screen's logic and layout without UI: when the controls rest, when a drag opens or closes Tune, and where each control sits). Tests use Swift Testing and run with `swift test`. Decision 11 of `add-scene-finder-and-library` later moved these targets into the `Core/` package and renamed `Player` to `PlayerLayout`.
- `Tunerr`: the iOS app target. It holds the SwiftUI screen, the Forest scene definition and the bundled audio, and it depends on the package.
- The Xcode project comes from `project.yml` through XcodeGen. Commit `project.yml`. Do not commit the generated `.xcodeproj`.

Alternative: one app target with all code. Rejected, because the tests would need the simulator and run slower.

### 3. Scene definitions as bundled JSON

A Scene is a JSON file in the format of the prototype engine (`prototypes/engine/README.md`): its Elements (each with its Sound variants, Timing, Placement range, Movement and Controls with labels), its Dials, its Sections (Dial targets and the list of next Sections), its Reactions and its Space. The app bundles a copy of `prototypes/scenes/forest/scene.json` and decodes it with `Codable` into Swift types. Each Element declares its response to each Dial as `[value at Dial 0, value at Dial 1]` for level, rate, run spacing, distance and swell, interpolated in between.

Alternative: Scenes as Swift code. Rejected, because the next change adds nine scenes that already exist as prototype JSON files, and hand-copying them into Swift invites drift.

### 4. Random numbers

The conductor takes a random number generator as a parameter. The app uses the system generator. Tests use a seeded generator, so a test that runs 10 simulated minutes gives the same events every run.

### 5. Audio graph

- Each continuous Element has two `AVAudioPlayerNode`s (for the 20 s rotation crossfade) into one `AVAudioMixerNode` for its level.
- Each random Element has a pool of 6 voices. A voice is `AVAudioPlayerNode` → `AVAudioUnitVarispeed` (pitch ±3%) → `AVAudioUnitEQ` with one low-pass band (distance) → `AVAudioMixerNode` (level and pan). Each voice mixer connects to two places with `AVAudioConnectionPoint`: the dry bus and the Space. If all voices are busy, the event is dropped.
- The Space is one `AVAudioUnitReverb` per Scene. The send level per voice follows distance.
- Distance maps as in the prototype: level falls by up to 20 dB, the low-pass falls from 16 kHz to 1.6 kHz, and the reverb send rises from 0.06 to 0.61.

Alternative: one `AVAudioSourceNode` with all mixing written by hand. Rejected for now: it needs real-time-safe Swift (no allocation, no locks) and more code. It is the fallback if decision 7 causes audible steps.

### 6. Seamless loops

At load, decode each bed variant to an `AVAudioPCMBuffer`. Trim 80 ms from each end (MP3 encoder padding), then fold the last 3 s into the first 3 s with an equal-power crossfade, as the prototype does. Schedule the result with the `.loops` option. Decode only the variant that plays and the one that comes next in rotation, so memory stays near 16 MB per decoded bed.

Keep the prototype MP3 files as they are. Do not re-encode them: iOS reads MP3, and a second lossy encode loses quality.

### 7. Level changes

The conductor sends level targets. The renderer ramps each mixer's `outputVolume` toward its target in steps every 10 ms, on a timer off the main thread. Gusts, Section changes and the level movement are all seconds long (each level move takes 4 s or more), so these steps should not be audible. For Sleep, the renderer applies a 200 ms or longer fade-in to each event voice, and lowers the Scene master by about 5 dB.

### 8. Scheduling events

The conductor looks 300 ms ahead. The renderer schedules each event at a sample time with `AVAudioTime`, so timing does not depend on the timer's jitter. The activity dots and the event line in the UI update from the same commands at the time each event plays.

### 9. Audio session

Use the `.playback` category so the silent switch does not mute the app. Do not add the background audio mode in this change.

### 10. UI

One SwiftUI screen, backed by an `@Observable` model on the main actor. The conductor runs on its own serial queue and publishes a small state snapshot (Section name, settle progress, latest event line, which dots to light) about 10 times per second.

## Risks / Trade-offs

- [Mixer volume steps can be audible during fast changes] → The 10 ms ramp is the first try. If the owner hears steps, move level control into an `AVAudioSourceNode` gain stage with per-sample ramps.
- [The prototype clips are 96 kbps MP3 previews, not the original files] → Good enough for the owner's test week. Replacing them with full-quality Freesound downloads needs a Freesound account and is a later task.
- [`AVAudioUnitReverb` presets sound different from the prototype's generated reverb] → Pick the preset by ear on the device. The spec only requires one shared Space.
- [The event rate with runs and answers can drift from the Amount setting] → A conductor test checks the 10-minute rate scenario from the element-playback spec and calibrates the pause length.
- [Decoding a bed variant at rotation time can cause a stutter] → Decode the next variant on a background queue at least 30 s before its crossfade.

## Migration Plan

None. This is the first app code.

## Open Questions

- Which reverb preset fits the Forest best. Decide by ear on the device.
- Whether the full-quality Freesound originals sound clearly better than the previews. Decide after the test week.
