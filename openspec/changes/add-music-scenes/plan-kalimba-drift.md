# Kalimba and Drift Implementation Plan (music track A)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add held notes, a moving low-pass and gain per composed layer, and music Sections in seconds, then ship Kalimba and Drift end to end for the owner's listening check.

**Architecture:** Both composers decide every note's time, so beat timing (Kalimba) and free timing in seconds (Drift) live in the composers on top of the existing `MusicClock` and `Timing.composed`. The engine adds held notes: a composed note can play a looped clip with a fade-in and a fade-out, released at its own time or with every held note of its layer. Pads, the drone and the shimmer are held notes, one loop per reference pitch, so a chord is a stack of held notes and a chord change fades one stack over the other at a set time. The composer also sets a low-pass and a gain per layer, and a distance offset per note.

**Tech Stack:** Swift 6, Swift Testing, AVAudioEngine, SwiftUI; Node with `playwright-core` driving the installed Google Chrome (`tools/music-render`); `afconvert`.

**Spec:** `openspec/changes/add-music-scenes/design.md`, `proposal.md` and the spec deltas in `specs/`. This plan covers step 2 of design.md section 10. Lessons and rulings from step 1 are in the Lo-fi progress notes, which are not in the repository.

**Shared render checks:** before the track branches are cut, `music` gets `Core/Tests/RendererTests/MusicRenderChecks.swift` with `render`, `voicesInUse` and `loudness` taken out of `LofiRenderTests.swift`, each taking a scene id. Use it. Do not move these helpers again.

**Order across tracks:** merge `music-a` into `music` after Task 5 passes its review, so track C can build its kick dip on the per-voice gain stack. Keep `EventVoices+Layer.swift` and its gain stack open for one more factor.

**Branch:** `music-a`, cut from `music` after the Lo-fi fix wave has merged into `music`. Work in a worktree of its own. Track B (Lounge, Jam) and track C (Techno: kick dip, hat cut-off) run on their own branches at the same time. `music-a` merges into `music` only after the owner's checks of Task 9 and Task 13.

## Global Constraints

- Obey `AGENTS.md`: lint with `swift format lint --strict -r -p iOS macOS Core/Sources Core/Tests Core/Package.swift TunerrUITests` (no findings), every Swift file at 700 lines or less, `xcodegen generate`, do not commit `Tunerr.xcodeproj`.
- Do not merge into `music`, `v1` or `main`. Do not push or tag. No attribution lines in commits.
- `Conductor` does not import AVFoundation. App code does not copy prototype code; the render tool runs it.
- Renderer additions go in new files where they can (`HoldEnvelope.swift`, `EventVoices+Layer.swift`); `Voice.swift`, `Command.swift` and `SceneRenderer.swift` get only the hooks, because track C changes them too.
- Composed notes are scheduled up to one bar or 1 s ahead, whichever is shorter (unchanged).
- Short notes: Apple Lossless in CAF, 44.1 kHz mono. Held-note loops: AAC at about 160 kbps, mono, 16 s (shimmer 8 s). No MP3.
- Decoded clip memory per scene at most 64 MB, and 68 MB for Drift; files on disk at most 8 MB for Kalimba and 10 MB for Drift. All six scenes together stay at 50 MB or less on disk.
- Sleep uses the engine's settle (1200 s). Each composer maps settle onto its prototype's 1800 s rules.
- Offline render tests render in 480-frame blocks.
- Fit: Kalimba and Drift fit Relax, Focus and Sleep.
- Remix moves only composed Elements' levels and Amounts and the composer's seed; Distances and the Tempo stay.
- Each music scene plays within 2 dB of Forest by the 150 Hz-cut RMS test that Lo-fi uses (`lofisGroovePlaysAsLoudAsForest`), set with `music.outputDb`.

## Review Focus

1. Pause and Play during a held pad: the pad, drone and shimmer sound again within 0.5 s of Play, at the same chord, and do not wait for the next chord change. Tests in Task 4 and Task 12.
2. A layer at Volume 0 when a chord starts, then raised: the held notes of that chord sound at once, because held notes are sent at any Volume (short notes at Volume 0 stay unsent). Test in Task 3.
3. Moving a layer's Distance or Glow while a held pad sounds: the change reaches the sounding notes within 0.2 s, not at the next chord. Tests in Task 3 and Task 5.
4. Thirty minutes of chord and Section changes, Purpose changes and Remix: no held note is left looping after its release, and no voice pool runs out. Test in Task 12 (and Task 8 for Kalimba).
5. The Kalimba Tempo moved in the middle of a phrase: the notes already planned keep their times and the next phrase uses the new beat. Test in Task 7.

---

### Task 1: Spec deltas, rulings and the task list for step 2

**Files:**
- Modify: `openspec/changes/add-music-scenes/specs/music-engine/spec.md`
- Modify: `openspec/changes/add-music-scenes/specs/music-scenes/spec.md`
- Modify: `openspec/changes/add-music-scenes/design.md` (decisions 5, 6 and 7)
- Modify: `openspec/changes/add-music-scenes/tasks.md` (a "Step 2: Kalimba and Drift" part)

- [ ] **Step 1:** Add music-engine requirements with scenarios: a music scene with one fixed tempo and no Tempo Dial; music Sections without bars last seconds, scaled by `music.sectionScale` per Purpose, with no Relax start hold; held notes (a looped clip, fade-in `1 − e^(−3t/fadeIn)`, fade-out `e^(−3t/fadeOut)` from the release, silent and free at `release + 1.8 × fadeOut`); release of every held note of a layer at a set time; held notes sent at any Volume; held notes sound again after Pause and Play; a low-pass per composed layer that the composer moves (the lower of it and the Distance low-pass wins); a gain per layer or per voice of a layer that the composer sets; a distance offset per note; a dry level that falls with Distance (`dryFarDb`) and a Distance per Element that overrides the scene's.
- [ ] **Step 2:** Add music-scenes requirements for Kalimba and Drift: scene, fit, Tempo (Kalimba only: 66 to 78 BPM base, default 72), layers in Tune with the labels and defaults of the prototypes (Kalimba: Kalimba How busy 0.5 / Distance 0.3, Answer How often 0.45 / Distance 0.5, Low tines How often 0.4 / Distance 0.35, Pad Glow 0.4 / Space 0.5; Drift: Pads Space 0.5 and no Amount, Drone Fifth 0.5 / Space 0.3, Bells How often 0.4 / Distance 0.5, Shimmer Sparkle 0.5 / Haze 0.6), Remix and saved Mixes, Relax, Focus and Sleep rules (from the composer tasks below), and the owner's listening check of each.
- [ ] **Step 3:** In `design.md`, record the rulings of this plan: (a) decision 5 and 6: pads, drone and shimmer play as held notes on voices, one mono loop per reference pitch, not as beds, because beds have no varispeed and play one loop; a chord change fades one stack of held notes over the other at a set time, which replaces "a crossfade of a bed at a set time" for these scenes; loops are 16 s (shimmer 8 s) to keep decoded memory at 64 MB or less per scene. (b) decision 6: the low-pass per layer is the lower of the layer cutoff and each voice's Distance cutoff, on the voice's existing low-pass, so it adds no nodes. (c) decision 7: Kalimba's Tempo Dial sets the base tempo from 66 to 78 BPM; the composer moves the beat with energy (×0.92 to ×1.08) and slows it by up to 25% in Sleep, as `kalimba.html:316` does. Drift has no tempo and no Tempo Dial. (d) decision 7: Drift pad Movement is dropped and the pad filter wanders at the prototype default of 0.45. (e) The prototype's slow level wiggle (±1.5 dB) is the engine's existing level movement.
- [ ] **Step 4:** Add the step 2 checklist to `tasks.md`, mirroring Tasks 2 to 13 of this plan.
- [ ] **Step 5:** Run `openspec validate --strict add-music-scenes`. Expected: valid.
- [ ] **Step 6:** Commit: `git commit -m "Spec held notes, layer tone and gain, Sections in seconds, Kalimba and Drift"`.

### Task 2: Music scenes with Sections in seconds and no Tempo Dial

**Files:**
- Modify: `Core/Sources/Conductor/MusicSetup.swift` (`tempoDial: String?`; `sectionScale: [Purpose: Double]`)
- Modify: `Core/Sources/Conductor/SceneFile.swift` (decode; `tempo` may be one value when there is no `tempoDial`)
- Modify: `Core/Sources/Conductor/SceneFileError.swift`
- Modify: `Core/Sources/Conductor/SceneConductor+Music.swift` (`requestedBPM` uses the fixed tempo without a Dial)
- Modify: `Core/Sources/Conductor/SceneConductor+Sections.swift` (`sectionSeconds()` multiplies by `music.sectionScale[purpose] ?? 1`)
- Modify: `Core/Sources/Conductor/SceneConductor.swift:146` (no start hold for a Scene with `music`)
- Test: `Core/Tests/ConductorTests/MusicSecondsTests.swift` (inline JSON fixtures, as `MusicSceneFileTests` does)

**Interfaces:**
- Produces: `MusicSetup.tempoDial: String?`; `MusicSetup.sectionScale: [Purpose: Double]` (default empty); JSON `"music": {"tempo": [60], "stepsPerBeat": 1, "beatsPerBar": 4, "swing": 0, "sectionScale": {"focus": 1.6, "sleep": 1.3}, ...}` with no `tempoDial`; top-level `"sectionLength": [90, 180]` as today.

- [ ] **Step 1: Write the failing tests:** `aMusicSceneWithOneTempoAndNoDialDecodes` (`bpm` is 60 at every Dial value); `aTempoRangeWithoutATempoDialIsRejected`; `musicSectionsWithoutBarsLastTheirSecondsTimesThePurposeScale` (sectionLength 60...120, Focus: every Section of a 2 h seeded run lasts 96 to 192 s; Relax 60 to 120 s); `aMusicSceneHasNoRelaxStartHold` (Relax, sectionLength 60...120: the first Section ends by 120 s); `theComposersPickStillChoosesTheNextSecondsSection` (stub composer always picks "b"); `aRequestedChangeOfASecondsSectionComesOnTheNextTick` (Remix in a seconds Section: the next Section starts within 0.1 s).
- [ ] **Step 2:** Run `swift test --filter MusicSecondsTests` in `Core/`. Expected: FAIL.
- [ ] **Step 3:** Implement. Lo-fi and every non-music scene behave as before.
- [ ] **Step 4:** Run `swift test --skip tenMinutes` in `Core/`. Expected: all pass (known flakes `inRealTimeAnEventStartsAtItsTimeWhenRendersRunAfterTheClockReading` and the forest-to-ocean crossfade must pass alone).
- [ ] **Step 5:** Commit: `git commit -m "Let a music scene count Sections in seconds and run on one tempo without a Dial"`.

### Task 3: Held notes, layer tone, layer gain and note distance in the conductor

**Files:**
- Modify: `Core/Sources/Conductor/Composer.swift` (`Note.hold`, `Note.distanceOffset`; `ComposerOutput.tones/gains/releases`; `Hold`, `LayerGain`, `HeldRelease`)
- Modify: `Core/Sources/Conductor/Command.swift` (`EventPlay.hold`; `Command.releaseHeld`, `.setNoteGain`, `.setHeldDistance`; `.setTone` doc: also composed Elements)
- Modify: `Core/Sources/Conductor/NoteMap.swift` (copy `hold`; distance plus offset, clamped to 0...1)
- Modify: `Core/Sources/Conductor/SceneConductor+Music.swift` (send held notes at any Volume; turn tones, gains and releases into commands; send `.setHeldDistance` when a composed Element's Distance changes)
- Modify: `Core/Sources/Conductor/SceneElement.swift` (`Variant.loop: Bool`)
- Modify: `Core/Sources/Conductor/MusicSetup.swift` (`MusicDistance.dryFarDb`, default 0)
- Modify: `Core/Sources/Conductor/SceneFile.swift` (manifest `loop`; music `distance.dryFarDb`; a notes Element's own `distance` block overrides the scene's)
- Modify: `Core/Sources/Renderer/SceneRenderer.swift` (the three new cases as no-ops, so the package compiles; Tasks 4 and 5 implement them)
- Test: `Core/Tests/ConductorTests/HeldNoteTests.swift`, `Core/Tests/ConductorTests/MusicSceneFileTests.swift`

**Interfaces:**
- Consumes: `Note`, `ComposerOutput`, `NoteMap`, `MusicState` (step 1).
- Produces:

```swift
public struct Hold: Equatable, Sendable {
    public var fadeIn: Double    // seconds; the prototype's setTargetAtTime(1, t, fadeIn / 3)
    public var fadeOut: Double   // seconds; from the release, silent at release + 1.8 × fadeOut
}
// Note: public var hold: Hold? = nil; public var distanceOffset = 0.0   (added to the Element's Distance)
// Note.release on a held note is when its fade-out starts. Nil holds it until a HeldRelease.
public struct LayerGain: Equatable, Sendable { public var layer: String; public var voice: String?; public var gain: Double }
public struct HeldRelease: Equatable, Sendable { public var layer: String; public var time: Double }   // each note fades over its own Hold.fadeOut
// ComposerOutput: public var tones: [String: Double] = [:]  (layer → low-pass Hz)
//                 public var gains: [LayerGain] = []         (linear, 1 = unchanged; latest per layer and voice wins)
//                 public var releases: [HeldRelease] = []
// EventPlay: public var hold: Hold? = nil
// Command:
case releaseHeld(element: String, time: Double)   // each over its own Hold.fadeOut; every held note of the Element that starts before `time`
case setNoteGain(element: String, voice: String?, gain: Double) // nil voice: every note of the Element
case setHeldDistance(element: String, distance: Double)         // the sounding held notes take this Distance
// Variant: public var loop = false     (manifest "loop": true)
// MusicDistance: public var dryFarDb = 0.0  (dry level in dB at Distance 1, in a straight line in dB from 0)
```

- [ ] **Step 1: Write the failing tests:** `heldNotesBecomePlaysWithTheirHold`; `aHeldNoteIsSentAtVolumeZeroAndAShortNoteIsNot` (Review Focus 2); `releasesBecomeReleaseHeldCommandsInTimeOrder`; `aLayerToneBecomesSetToneOnlyWhenItMovesByOnePercent`; `aLayerGainBecomesSetNoteGainOnlyWhenItChanges` (per voice and per layer); `aDistanceOffsetAddsToTheElementsDistanceAndClamps` (0.9 + 0.3 → 1); `aDistanceChangeSendsSetHeldDistanceOnceForEachComposedElement` (Review Focus 3); `aManifestLoopEntryMakesALoopVariant`; `anElementDistanceBlockOverridesTheScenes`; `dryFarDbDecodesAndDefaultsToZero`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. The conductor keeps the last sent tone and gain per layer (and voice) in `MusicState`.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass (known flakes aside), Lo-fi tests unchanged.
- [ ] **Step 5:** Commit: `git commit -m "Let a composer hold notes and set a tone, a gain and a distance offset per layer"`.

### Task 4: Renderer: held notes

**Files:**
- Create: `Core/Sources/Renderer/HoldEnvelope.swift` (a pure value: start, fadeIn, release, fadeOut → `gain(at:)`, `end`)
- Create: `Core/Sources/Renderer/EventVoices+Hold.swift` (`releaseHeld(at:)`, `restartHeld(clock:)`)
- Modify: `Core/Sources/Renderer/Voice.swift` (hooks only: schedule a loop variant with `.loops`; keep a `HoldEnvelope?`; `updateGain` multiplies by it; at its end stop the player and free the voice; busy until the end, or forever while unreleased)
- Modify: `Core/Sources/Renderer/SceneRenderer.swift` (load a loop variant as decoded, with no fold: the render tool makes the seamless loop; apply `.releaseHeld`)
- Modify: `Core/Sources/Renderer/SceneRenderer+Session.swift` (on resume, after the voices stop, restart the held ones)
- Test: `Core/Tests/RendererTests/HeldNoteRenderTests.swift`, `Core/Tests/RendererTests/HoldEnvelopeTests.swift`

**Interfaces:**
- Consumes: `EventPlay.hold`, `EventPlay.release`, `Command.releaseHeld`, `Variant.loop` (Task 3).
- Produces: `struct HoldEnvelope { init(start: Double, hold: Hold, release: Double?); mutating func release(at: Double); func gain(at: Double) -> Double; var end: Double? }`; `EventVoices.releaseHeld(at time: Double)` (each note fades over its own `Hold.fadeOut`); `EventVoices.restartHeld(clock: ClockReading)`. A later release never makes a held note last longer than an earlier one.

- [ ] **Step 1: Write the failing tests:** `theEnvelopeFollowsThePrototypesCurves` (fadeIn 3: gain 0.632 ± 0.01 at 1 s; release at 10, fadeOut 3: 0.368 ± 0.01 at 11 s; 0 at and after 15.4 s); `aHeldNoteLoopsPastItsClipLength` (a 4 s sine loop held 10 s: RMS of 8 to 9 s within 1 dB of 2 to 3 s; no sample step above −60 dBFS at the loop seams); `aReleasedHeldNoteGoesSilentAndFreesItsVoice` (pool of 1: silent after release + 1.8 × fadeOut, and a next note then plays); `releaseHeldEndsTheElementsHeldNotesStartedBeforeItsTime` (a held note that starts after the time keeps playing); `heldNotesSoundAgainRightAfterPauseAndPlay` (Review Focus 1: RMS of the first 0.5 s after Play within 3 dB of before Pause); `aShortNoteOfALoopElementStillPlaysOnce` (no hold: the loop variant plays once and the voice frees).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement. The envelope steps with the 10 ms ramps, as `updateGain` does.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass, including `lofiNotesPlayAgainAfterPauseAndPlay`.
- [ ] **Step 5:** Commit: `git commit -m "Hold a looped note with fades, release it at a set time, and keep it across Pause"`.

### Task 5: Renderer: layer tone, note gain and dry level at Distance

**Files:**
- Create: `Core/Sources/Renderer/EventVoices+Layer.swift` (`tone: Ramp?`, gains per voice name, `setTone`, `setNoteGain`, `setHeldDistance`)
- Modify: `Core/Sources/Renderer/Voice.swift` (hooks only: keep the Distance cutoff and the note's voice name; set `band.frequency` to the lower of the Distance cutoff and the layer tone, only when it changes; apply `dryFarDb`; multiply by the voice's gain)
- Modify: `Core/Sources/Renderer/SceneRenderer.swift` (`.setTone` also reaches `events`; apply `.setNoteGain` and `.setHeldDistance`)
- Test: `Core/Tests/RendererTests/LayerToneRenderTests.swift`

**Interfaces:**
- Consumes: `Command.setTone/setNoteGain/setHeldDistance`, `MusicDistance.dryFarDb` (Task 3).
- Produces: a composed Element's voices follow a ramped layer cutoff (ramp `levelRampSeconds`) and a gain per voice name and for the whole Element; `setHeldDistance` resets the cutoff, the Space send and the dry level of the sounding held notes.

- [ ] **Step 1: Write the failing tests:** `theLayerToneDullsEveryVoiceOfTheElement` (noise clip; tone 500 Hz: energy above 4 kHz falls by 20 dB or more); `theLowerOfDistanceAndLayerToneWins` (Distance cutoff 1 kHz, tone 8 kHz: as Distance alone); `aNoteGainForOneVoiceChangesOnlyThatVoice` ("root" and "fifth" voices; fifth gain 0: the fifth's frequency is gone, the root stays within 0.5 dB); `aDryFarDbLowersTheDryLevelWithDistance` (−14 at Distance 1: dry RMS 14 ± 0.5 dB lower); `setHeldDistanceMovesASoundingHeldNote` (Review Focus 3); `aSceneWithoutMusicIsUnchanged` (Forest render identical to before, as `aSceneWithoutMusicHasTheSameGraphAsBefore`).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Give a composed layer a moving low-pass, a gain per voice and a dry level that falls with Distance"`.

### Task 6: Render tool: loops, and the Kalimba files

**Files:**
- Modify: `tools/music-render/render.mjs` (a `loop` entry: render `seconds + 3` s, fold it into a seamless AAC loop of `seconds` whose level stays steady across the seam for tonal content (an equal-gain fold of the continuing tail, not the app's equal-power bed fold), manifest `"loop": true`; the decoded file is exactly `seconds` long with no encoder priming at the seam; report decoded memory per scene; size limit per scene from the adapter)
- Create: `tools/music-render/adapters/kalimba.mjs`
- Modify: `tools/music-render/README.md`
- Create: `Resources/Audio/kalimba/*.caf`, `*.m4a`, `manifest.json`

**Interfaces:**
- Produces: voices `tine` (from `tine()`, `kalimba.html:254-277`: one reference every 4 semitones from MIDI 31 to 103, velocities 0.6 and 0.85, `d` 0, the nominal length `lerp(2.6, 0.9, …)` with no random spread, layer `kalimba`; the answer and low tines play the same files from their own Elements' manifests entries), `pad-sine` (MIDI 31 to 43, every 4 semitones) and `pad-tri` (MIDI 43 to 71, every 4 semitones) as 16 s mono loops of one detuned pair from `padGroup()` (`kalimba.html:280-294`: two oscillators at ±(3 + 4R) cents with their slow detune LFOs, no filter, no pan), each with `levelDb`, `voice`, `midi`, `velocity`.

- [ ] **Step 1:** Write the adapter. The pad filter, the pad gain envelope and the pan come from the app (layer tone, held-note fades, note pan), not the files.
- [ ] **Step 2:** Run `node render.mjs kalimba`. Expected: notes in CAF, loops in M4A, printed disk size and decoded memory.
- [ ] **Step 3:** Check: every file decodes with `afinfo`; a note starts within 1 ms; a loop has no step above −60 dBFS at its seam, its 50 ms RMS across the seam stays within 1 dB of the loop's mean, and its decoded length is `seconds` within one sample; folder at most 8 MB; decoded memory at most 64 MB.
- [ ] **Step 4:** Commit: `git commit -m "Render the Kalimba prototype's tines and pad notes, with looped pad notes"`.

### Task 7: KalimbaComposer

**Files:**
- Create: `Core/Sources/Conductor/Composers/KalimbaComposer.swift` (split into `KalimbaComposer+Phrases.swift` if it passes 400 lines)
- Modify: `Core/Sources/Conductor/Composers/MusicTheory.swift` (pentatonic scales, `scaleNotes`, `nearestIndex`, `homeNear` if not already there)
- Modify: `Core/Sources/Conductor/Composer.swift` (`Composers.make(id: "kalimba")`)
- Test: `Core/Tests/ConductorTests/KalimbaComposerTests.swift`

**Interfaces:**
- Consumes: `Composer`, `ComposerContext`, `Note.hold`, `Note.distanceOffset`, `ComposerOutput.tones/gains/releases` (Task 3); voices `tine`, `pad-sine`, `pad-tri` (Task 6).
- Produces: `struct KalimbaComposer: Composer`, following `prototypes/music/kalimba.html`, each rule with a short comment citing its line:
  - Scales and keys: `SCALES` 151-157, the start key 158, `nextKey` 389-396 (Relax only gets hirajōshi and the wider root moves).
  - Beat: `60 / (clock.bpm × (0.92 + 0.16 × energy) × (1 − 0.25 × settle))`, from 316, with `clock.bpm` the Tempo Dial's base (72 by default).
  - Energy: target `0.5 + (section.energy − 0.5) × scale − 0.3 × settle`, never rising in Sleep, eased with a 15 s time constant (422-424), starting at the start Section's energy (528); `scale` 1, 0.4, 0.7 for Relax, Focus, Sleep (178-182).
  - Phrases: `genPhrase` 318-343 (the motif returns with 35% chance; length and durations from energy and Amount), `planPhrase` 354-384 (rests, the low tine chance, the play chance, timing spread ±10 ms, pan by side, distance offset `0.3 × settle`), `answerPhrase` 345-352 (the answer an octave up; canon in Layered with Relax only). A phrase is planned when its start falls inside the window; its later notes wait in the composer and come out in later windows.
  - Sections: `SECTIONS` 171-176 as the Section `energy` and the per-layer dB offsets (`gains`, scaled by the Purpose scale, eased with a 5 s time constant, 427); `nextSection` 397-414 (Sleep: rest once settle passes 0.5 or once in rest, else sparse); a breath of 2 beats before the first phrase of a new Section (355). A new Section that is a different one changes the key, flips the side with 30% chance and changes the pad (408-412).
  - Pad: four held notes per key at `root − 24` (pad-sine, velocity 0.5), `root − 12` (1), `root − 5` (0.8), `root + colour` (0.5) (284-285), pan ±0.25 at random; a change releases the old pad with fade `fade` and starts the new one with fade-in `fade`, `fade = rnd(6, 10) × slow` (412), the first pad at start with fade 5 (530).
  - Glow: the `pad` tone `padCut` (279) breathing by `2^((2R − 1) × 0.5 × (1 − 0.6 × settle))` toward a new target every `tc × (1 + R)` with `tc = rnd(4, 9)`, clamped 80 to 6000 Hz (432-436), eased by the composer and sent in `tones`.
  - Bus tone: `18000 × 0.09^settle` (430).
  - The first phrase starts 1.5 s after the start (531).

- [ ] **Step 1: Write the failing tests** (seeded, a `MusicClock` at 72 BPM, 1 step per beat, 4 beats per bar): `everyMelodyNoteIsInTheSectionsScale`; `aPhraseEndsOnTheRootOrTheFifth`; `theAnswerIsAnOctaveAboveAndEndsAtHome`; `aCanonOnlyHappensInLayeredWithRelax`; `theBeatFollowsTheTempoDialEnergyAndSettle` (Dial 72, energy 0.5, settle 0: beat 60 / 72 s; settle 1: the tempo is 25% lower, so the beat is 1 / 0.75 times as long, about 33% longer); `aTempoChangeKeepsThePlannedNotesAndTheNextPhraseUsesTheNewBeat` (Review Focus 5); `aNewSectionChangesTheKeyAndReleasesThePadOnce` (one `HeldRelease` for `pad`, four held pad notes, all in the new key); `theSameSectionAgainKeepsTheKeyAndThePad`; `focusKeepsEnergyBetween042And054` (after the first 120 s, because Focus starts at 0.6 and eases to 0.54 with a 15 s time constant; Focus allows Sparse 0.3 and Flowing 0.6, so the target is 0.5 + (energy − 0.5) × 0.4); `sleepGoesFromSparseToRestAndStays` (via `nextSection` at settle 0.2, 0.6, 1.0, and from rest at 0.2); `energyNeverRisesInSleep`; `glowStaysBetween80And6000Hz`; `notesComeOutInsideTheWindowInTimeOrderWhateverTheTickSize` (same seed, windows of 0.1 s and 1 s: the same voices, pitches and times); `remixChangesThePhrasesButNotTheKey`.
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Compose Kalimba as the prototype does: pentatonic phrases, answers, low tines and a breathing pad"`.

### Task 8: The Kalimba scene in the apps

**Files:**
- Create: `Resources/Scenes/kalimba.json`
- Modify: the art views in `Core/Sources/Common/Art` only if a detail needs a shape or motion the art system lacks
- Test: `Core/Tests/ForestTests/` pattern for bundled scenes (`KalimbaSceneTests.swift`, as `LofiSceneTests` loads `lofi.json`), `Core/Tests/RendererTests/KalimbaRenderTests.swift`, `Core/Tests/CommonTests/` (Remix and Mix), `TunerrUITests/MusicUITests.swift`

`kalimba.json`: `kind: "music"`, `fit` all true, `symbol`, `line`; `music`: composer `kalimba`, tempo `[66, 78]`, `tempoDial: "tempo"`, 1 step per beat, 4 beats per bar, swing 0, `sectionScale {focus 1.6, sleep 1.3}`, compressor threshold −16, headroom 8, attack 0.01, release 0.3 (207), `busTone [1620, 18000]`, `distance` from the layer chain (241-243: send `[0.08, 0.88]`, cutoff `[18000, 3240]`, `dryFarDb −12`), `outputDb` measured; `sectionLength [60, 120]`; Sections sparse, flowing, layered, rest with their energy, notes and `next` (171-176); `purposes` focus `[sparse, flowing]`, sleep `[sparse, rest]`; the Tempo Dial with words "66 BPM" to "78 BPM"; `space` from the 4.5 s wooden room (212-213) within what the engine's Space allows; Elements `kalimba`, `answer`, `low` (each with its own `distance` from the note chain, 271-272: send `[0.12, 0.82]`, cutoff `[14000, 2100]`, `dryFarDb −14`) and `pad`, with `vol`, `amount`, `dist` and labels from `ELS` (161-166), `sleepDb` = `SLEEP_DB` + 8 (183, 431): 14, 16, 14, 13, `levelDb` maps from the render tool's output, and `voices` sized by the busiest test below; `art`: a palette, three ridges and a kalimba whose tines hop with the kalimba layer, plus one detail that glows with the pad.

- [ ] **Step 1: Write the failing tests:** `kalimbaLoadsFromTheBundle`; `sixtySecondsOfKalimbaRenderWithNoDroppedNotesAndNoClipping` (offline, seeded, Relax in Flowing: drop counter 0, peak below −0.3 dBFS); `noKalimbaNoteIsDroppedAtTheBusiestSetting` (Amounts 1, Tempo 78, Layered, 10 min conductor run counting voices busy per Element against `voices`); `thirtyMinutesOfKalimbaLeaveNoHeldNoteLooping` (Review Focus 4: Section changes, a Purpose change every 5 min, two Remixes; at the end at most 8 held pad voices are busy); `kalimbaPlaysAsLoudAsForest` (within 2 dB, as `lofisGroovePlaysAsLoudAsForest`); `kalimbasDecodedClipsFitIn64MB`; `remixLeavesKalimbasTempoAndDistances`; `aSavedKalimbaMixKeepsTempoAmountAndDistance`; UI test `testKalimbaShowsUnderMusicAndPlays` (Tune has Tempo and the Glow row).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Write `kalimba.json` and the art; make the tests pass.
- [ ] **Step 4:** Run all checks: lint, the 700-line check, `swift test --skip tenMinutes`, both builds, the UI tests on a simulator of your own with `-test-timeouts-enabled YES -maximum-test-execution-time-allowance 300`, `openspec validate --strict add-music-scenes`. Expected: all pass (known flakes aside).
- [ ] **Step 5:** Save light and dark screenshots of Kalimba's Home page, player and Tune to the scratchpad folder the controller names.
- [ ] **Step 6:** Commit: `git commit -m "Add the Kalimba scene: Tempo, Glow, art and an end-to-end render test"`.

### Task 9 (controller): Kalimba owner check

- [ ] Render 60 s of the prototype in Chrome and 60 s of the app offline, both in Relax starting in Flowing, RMS-matched, and put both on the assessment page with the screenshots (published from the main session).
- [ ] Install on the owner's iPhone and list what to check: phrases and answers, the pad under key changes, Glow, Tempo, Pause and Play during the pad, Sleep.
- [ ] Go on with Task 10 while the owner listens. Record the verdict and any fix in the ledger and `backlog.md`.

### Task 10: The Drift files

**Files:**
- Create: `tools/music-render/adapters/drift.mjs`
- Create: `Resources/Audio/drift/*.caf`, `*.m4a`, `manifest.json`

**Interfaces:**
- Produces, from `prototypes/music/drift.html`, each with `levelDb`, `voice`, `midi`, `velocity`:
  - `pad` 16 s mono loops of one detuned sawtooth pair with its slow detune drift (`padGroup()`, 262-276), MIDI 45 to 75, every 4 semitones, no filter or pan.
  - `drone` 16 s loops of the root part (`droneGroup()`, 277-288: two sines, the triangle and the saw through the 700 Hz low-pass, no breathing) and `fifth` 16 s loops of the fifth part (the two upper sines through the same low-pass), MIDI 33 to 45, every 4 semitones.
  - `shimmer` 8 s loops of one partial (two sines a slow beat apart, `shimmerGroup()`, 289-301, through the 900 Hz high-pass, steady level), MIDI 81 to 105, every 4 semitones.
  - `bell` notes (`bell()`, 303-316, `d` 0, a fixed length of 4.75 s scaled by the high-pitch factor), MIDI 69 to 103, every 4 semitones, velocities 0.55 and 0.8.

- [ ] **Step 1:** Write the adapter.
- [ ] **Step 2:** Run `node render.mjs drift`.
- [ ] **Step 3:** Check as in Task 6, with the folder at most 10 MB and decoded memory at most 64 MB.
- [ ] **Step 4:** Commit: `git commit -m "Render the Drift prototype's pads, drone, fifth, shimmer and bells"`.

### Task 11: DriftComposer

**Files:**
- Create: `Core/Sources/Conductor/Composers/DriftComposer.swift` (split into `DriftComposer+Layers.swift` if it passes 400 lines)
- Modify: `Core/Sources/Conductor/Composer.swift` (`Composers.make(id: "drift")`)
- Test: `Core/Tests/ConductorTests/DriftComposerTests.swift`

**Interfaces:**
- Consumes: as Task 7; voices from Task 10.
- Produces: `struct DriftComposer: Composer`, following `prototypes/music/drift.html`, each rule citing its line. All times are seconds on the window; the clock's tempo is not used.
  - Chords: `QUAL` 150-156, the start chord 157, `nextChord` 355-362; a chord lasts `rnd(120, 240) × slow × (1 + 2 × settle)` s (370); a change fades over `rnd(14, 26) × slow` (364), the first over 6 s.
  - Pads: five held notes per chord at `root + 12 + interval` with velocity `1 − interval / 40` (266-270), pan ±0.45 at random; on a change, a `HeldRelease` of `pad` and the new stack; the chord fade is each pad note's `Hold.fadeOut`.
  - Drone: held `drone` and `fifth` notes on the root, changed only when the root moves, with fade × 1.3 (365, 369); the `fifth` gain is `1.4 × the drone's Amount` (233), sent as a `LayerGain` for voice `fifth`, where gain 1 is the fifth part's level against the root part at `fifthGain()` 1 in the prototype (check how `levelDb` scales each Variant, as for Lo-fi's voices, and keep that balance).
  - Shimmer: per chord, one partial per pitch in `root + 48 + (interval mod 12)` plus `root + 60` (293); each partial decides every `rnd(3, 9) × lerp(1.4, 0.6, 0.5)` s whether to glint, with chance 0.55 (413-417 at Sparkle 0.5): a glint is a held note with fade-in and fade-out `rnd(1.5, 4)`, velocity `0.3 + 0.7R`, released at the next decision; a chord change releases the shimmer layer with the chord fade. Sparkle sets the shimmer layer's gain (design decision 7): `LayerGain` of `shimmer` = `0.4 + 1.2 × Sparkle` (builder's call: 1 at the default 0.5).
  - Bells: `bellNotes` 319-323, `bellRate` 324-328, `fireBell` 330-345 (index walk, runs of 2 to 4 with chance `0.22 × (1 − settle)`, gaps from an exponential draw with a 0.4 s floor, velocity, pan, distance offset `(R − 0.5) × 0.4 + 0.3 × settle`), the first bell 8 s after the start (510).
  - Pad filter: the `pad` tone `padCut` (261) wandering by `2^((2R − 1) × span)` with `span = (0.2 + 1.4 × 0.45) × move × (1 − 0.7 × settle)` and `tc = lerp(8, 2, 0.45)`, clamped 80 to 8000 Hz (407-412); `move` 1, 0.5, 0.6 for Relax, Focus, Sleep (176-180).
  - Energy: as Kalimba with a 20 s time constant (397-399), starting at 0.7 × the start Section's energy (507). Sections set per-layer dB offsets as `gains`, eased with a 6 s time constant (400-402).
  - Sections: `nextSection` 373-386 (Sleep: deep, then still once in deep or still).
  - Bus tone: `18000 × 0.09^settle` (405).

- [ ] **Step 1: Write the failing tests** (seeded): `aChordStackHasFiveHeldPadNotesInItsVoicing`; `aChordChangeReleasesTheOldStackOnceAndItsNotesCarryTheChordFade`; `theDroneChangesOnlyWhenTheRootMoves`; `theFifthGainFollowsTheDronesAmount`; `chordsChangeEvery120To240SecondsTimesSlowAndSettle`; `bellsStayInTheChordsPentatonicFromRootPlus36ToPlus58`; `bellsComeAtTheirRate` (Amount 0.4, energy 0.8, Open, Relax: 20 min of bells within 20% of `bellRate × 20`); `shimmerGlintsAreReleasedBeforeTheNextChordEnds`; `deepTurnsTheShimmerDown30dBInRelax` (the shimmer `LayerGain` eases to −30 dB plus the Sparkle gain); `sleepGoesDeepThenStillAndStays`; `energyNeverRisesInSleep`; `focusOnlyUsesRisingOpenAndStill`; `notesComeOutInsideTheWindowInTimeOrderWhateverTheTickSize`; `remixChangesTheChordPathButLeavesTheSoundingChord` (no `HeldRelease` at the Remix itself).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `swift test --skip tenMinutes`. Expected: all pass.
- [ ] **Step 5:** Commit: `git commit -m "Compose Drift as the prototype does: drifting chords, drone and fifth, glinting shimmer and bells"`.

### Task 12: The Drift scene in the apps

**Files:**
- Create: `Resources/Scenes/drift.json`
- Test: `Core/Tests/ForestTests/` pattern (`DriftSceneTests.swift`), `Core/Tests/RendererTests/DriftRenderTests.swift`, `Core/Tests/CommonTests/` (Remix and Mix), `TunerrUITests/MusicUITests.swift`

`drift.json`: `kind: "music"`, `fit` all true; `music`: composer `drift`, tempo `[60]`, no `tempoDial`, 1 step per beat, 4 beats per bar, swing 0, `sectionScale {focus 1.6, sleep 1.3}`, compressor threshold −16, headroom 8, attack 0.03, release 0.4 (205), `busTone [1620, 18000]`, `distance` from the layer chain (238-240: send `[0.08, 0.88]`, cutoff `[18000, 3240]`, `dryFarDb −12`), `outputDb` measured; `sectionLength [90, 180]`; Sections rising, open, deep, still (169-174); `purposes` focus `[rising, open, still]`, sleep `[deep, still]`; `space` from the 9 s hall (210-211) within what the engine's Space allows; Elements `pad` (no `amount`, label Space), `drone` (Amount Fifth, `tremolo {rate 0.045, depth 0.15}` for the breathing, 285), `bells` (its own `distance` from the note chain, 311-312: send `[0.15, 0.85]`, cutoff `[16000, 1920]`, `dryFarDb −14`), `shimmer` (Amount Sparkle, Distance Haze), with `vol`, `amount`, `dist` from `ELS` (160-165), `sleepDb` = `SLEEP_DB` + 9 (181, 406): 15, 13, 19, 29, `levelDb` maps from the render tool's output, and `voices` sized by the tests; `art`: a palette, three ridges, a bell that pulses with the bells layer and a detail that glows with the pads.

- [ ] **Step 1: Write the failing tests:** `driftLoadsFromTheBundle` (no Tempo row); `ninetySecondsOfDriftRenderWithNoDroppedNotesAndNoClipping`; `aDriftChordChangeCrossfadesWithNoGap` (offline render across a forced chord change: the 1 s RMS never drops more than 6 dB below the lower of the two chords' levels); `thirtyMinutesOfDriftLeaveNoHeldNoteLooping` (Review Focus 4: Purpose changes, two Remixes, Volume 0 and back on the pad; busy voices per Element stay within `voices`, and released notes end by release + 1.8 × fade); `driftPadsSoundAgainRightAfterPauseAndPlay` (Review Focus 1); `driftPlaysAsLoudAsForest`; `driftsDecodedClipsFitIn64MB`; `remixLeavesDriftsDistances`; `aSavedDriftMixKeepsAmountAndDistance`; UI test `testDriftShowsUnderMusicAndPlays` (Tune has no Tempo row and no Amount on Pads).
- [ ] **Step 2:** Run them. Expected: FAIL.
- [ ] **Step 3:** Write `drift.json` and the art; make the tests pass.
- [ ] **Step 4:** Run all checks as in Task 8, Step 4, plus the full `swift test` once.
- [ ] **Step 5:** Save light and dark screenshots of Drift's Home page, player and Tune.
- [ ] **Step 6:** Commit: `git commit -m "Add the Drift scene: held chords, art and an end-to-end render test"`.

### Task 13 (controller): Drift owner check and the branch end

- [ ] Render 90 s of the prototype and of the app from the start in Relax (Rising: the first chord fades in, bells and shimmer start), RMS-matched, plus 60 s of each across one chord change (the prototype with fast mode off, started at a chord change), on the assessment page with the screenshots.
- [ ] Install on the owner's iPhone; list what to check: the chord drift, the drone and Fifth, bells, shimmer, Sleep, Pause and Play.
- [ ] After both verdicts: run one whole-branch review, merge `music` into `music-a` and run all checks, then ask the owner before `music-a` merges into `music`.
