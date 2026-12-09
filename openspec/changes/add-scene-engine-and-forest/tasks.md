# Tasks

## 1. Project setup

- [x] 1.1 Create the `TunerrEngine` Swift package with the `Conductor` and `Renderer` targets and a test target, and verify that `swift test` runs and passes with one placeholder test
- [x] 1.2 Create `project.yml` for the `Tunerr` iOS app (SwiftUI, deployment target from `openspec/config.yaml`, depends on `TunerrEngine`), and verify that `xcodegen generate` and an `xcodebuild` build for the iOS simulator succeed
- [x] 1.3 Add a `.gitignore` that excludes the generated `.xcodeproj`, build products and `.DS_Store`, and verify that `git status --ignored` in a scratch clone lists those paths as ignored

## 2. Conductor model and clock

- [x] 2.1 Add the types Scene, SceneElement, Sound (variants), Timing (continuous, random), Placement, Movement, Controls (fixed slots with labels), Dial, Section, Reaction, Space and Purpose, and verify with a test that builds a two-Element test Scene
- [x] 2.2 Add the seeded random generator, the 100 ms tick, the 300 ms lookahead and the command output, and verify with a test that two runs with the same seed give the same commands
- [x] 2.3 Add the Control state with the variant rule (at least one variant stays on) and Volume zero (no new events), and verify both element-playback scenarios in tests

## 3. Element behavior in the conductor

- [x] 3.1 Add random Timing with runs, pauses and per-event pitch and level variation, and verify the 10-minute average-rate scenario and the run scenario in tests
- [x] 3.2 Add Placement (new side and spread distance per run), and verify in a test that every event in a run has the same variant, side and distance
- [x] 3.3 Add continuous Timing with variant rotation every 2 to 4 minutes and a 20 s crossfade, and verify the rotation scenario in a test
- [x] 3.4 Add level movement (about ±2.5 dB with Relax, ±1.5 dB with Focus and Sleep, each move 4 s or more, always on) and slow modulation with gusts, and verify in tests that levels stay inside the limits, that no move is faster, and that a gust rises, holds and falls
- [x] 3.5 Add quiet and busy spells (1 to 3 minutes) for random Elements, and verify in a test that the rate changes over a 10-minute run

## 4. Scene dynamics in the conductor

- [x] 4.1 Add Dials with smooth changes and the per-Element Dial response tables, and verify the smooth-change and adding-an-Element scenarios in tests
- [x] 4.2 Add Sections with random next-Section choice, Section length and fast-forward, and verify the Section-end and normal-length scenarios in tests
- [x] 4.3 Add the rule that Dials move Elements around the user's settings, and verify the quiet-birds scenario in a test
- [x] 4.4 Add Reactions with a time limit and the plain-words event lines, and verify the Reaction-ends scenario and the event line in tests
- [x] 4.5 Let a Reaction watch one variant of its source Element, and verify the reaction-limited-to-one-variant scenario in a test
- [x] 4.6 Let run spacing respond to Dials, and verify the run-spacing scenario in a test

## 5. Purpose

- [x] 5.1 Add Relax (50% size, start Section held 3 minutes) and Focus (allowed Sections, 40% of full size, fewer Reactions that add events, hush Reactions at the Relax rate, events within about 6 dB of the bed, pitch spread ±1%, switch away from a disallowed Section), and verify the Relax and Focus scenarios in tests
- [x] 5.2 Add Sleep (allowed Sections, 50% size, 20-minute settle, events down to 5% of their rate, sharp events gone by the end of the settle, stream fades less, fast-forward settles in 2 minutes, leaving Sleep undoes the settle), and verify all Sleep scenarios in tests
- [x] 5.3 Add the Sleep attack fade (200 ms or more) and the 5 dB lower Sleep level in the renderer, and verify both with an offline render test
- [x] 5.4 Put each Purpose value in one place with a comment that points to the research report, mark the Relax size and the Sleep event rate as provisional until the owner's listening answers, and verify that a search for "provisional" finds those two values

## 6. Renderer

- [ ] 6.1 Set the audio session to the `.playback` category, and verify on the simulator that audio plays with the silent switch on (Waiting on the owner: check on a device that audio plays with the silent switch on.)
- [x] 6.2 Add bed loading (decode, trim 80 ms, fold a 3 s equal-power crossfade, loop) and verify with an offline manual-rendering test that the sample step at the loop point is no larger than the largest step elsewhere in the clip
- [x] 6.3 Add the voice pool (player, varispeed, low-pass, mixer with dry and Space sends) and sample-time event scheduling, and verify with an offline render test that an event starts at its commanded sample time and that a seventh event is dropped
- [x] 6.4 Add level ramps every 10 ms, the rotation crossfade with background decode of the next variant, and one reverb per Scene, and verify with an offline render test that a level change from 0 to 1 takes no less than the ramp time

## 7. Forest scene

- [x] 7.1 Copy the clips from `prototypes/forest/assets/` into the app bundle as they are, and verify that the app bundle contains every file that `prototypes/forest/assets/manifest.json` lists
- [x] 7.2 Bundle a copy of `prototypes/scenes/forest/scene.json` and decode it into the conductor types (four Elements, three variants each, defaults, Gusts control, the Wind and Activity Dials, the four Sections, spells), and verify that decoding fails with a clear error on a malformed file, and verify the default-settings, gusts-steady, lively and breezy scenarios in tests
- [x] 7.3 Decode the `sharp` mark on event Elements and mark the Woodpecker sharp in the bundled Forest file, and verify the woodpecker-mark scenario in a test
- [x] 7.4 Add the Reactions: a strong gust hushes the birds, the woodpecker calls in the quiet after it, and birds answer each other, and verify the strong-gust and answer scenarios in tests
- [x] 7.5 Write `CREDITS` from `prototypes/forest/raw/meta.json` (URL, author, license for each file), and verify that every bundled Forest file has an entry

## 8. Scene player screen

- [x] 8.1 Build the full-screen player: Scene name, Section, play and pause with fades, a color field for the art, and the user Dial sliders, and verify on the simulator that play and pause work and the Forest shows no Dial sliders
- [x] 8.2 Build the control bar with the Purpose control, Remix (new Volumes inside the Purpose's limits and a new allowed Section, with Undo for 5 s) and the Tune button, and verify on the simulator that a Purpose change applies while audio plays and the remix-and-undo scenario
- [x] 8.3 Build the P5 land panel: a plain band per Scene as the nearest layer (the finder change adds the land art), the play button on its crest, the Dials and the bar on it, and the 4 s rest with the first-tap wake, and verify the controls-kept, same-places and rest-and-wake scenarios on the simulator
- [ ] 8.4 Build Tune on the panel: Tune and a drag on the top edge (130 pt or a flick) pull the panel higher to show the overall volume and the Element rows with name, Volume, activity dot, expand button, the other Controls in slot order and the variant toggles, and verify on the simulator that the sound does not break when Tune opens, that each Forest row changes the sound and the close-by-drag scenario (Waiting on the owner: check by ear that the sound does not break when Tune opens and that each Forest row changes the sound.)
- [x] 8.5 Make the player dark and dim with Sleep, and verify on the simulator in light mode that Sleep turns the player dark
- [x] 8.6 Build the hidden test panel (long press on the Scene name) with fast-forward and the latest event line, and verify on the simulator that fast-forward changes the Section within 20 seconds
- [ ] 8.7 Add VoiceOver labels and Dynamic Type support, and verify with the Accessibility Inspector that every control reads its Element, label and value (Waiting on the owner: Accessibility Inspector pass on every control.)

## 9. Integration

- [ ] 9.1 Play the Forest on the simulator for 10 minutes with fast-forward on and each Purpose in turn, and verify that no errors are logged and memory stays below 150 MB (Waiting on the owner: the soak run with a memory reading.)
- [ ] 9.2 Install the app on the owner's iPhone from Xcode, and verify with the owner that the Forest plays and sounds like the prototype (Waiting on the owner: install on the iPhone and listen.)
